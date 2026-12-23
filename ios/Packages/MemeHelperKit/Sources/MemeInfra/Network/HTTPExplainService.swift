import Foundation
import MemeCore

public struct HTTPExplainService: ExplainService {
    public struct Timeouts: Sendable, Equatable {
        /// От отправки запроса до первого события.
        public var firstEvent: Duration
        /// Между соседними событиями.
        public var betweenEvents: Duration

        public init(
            firstEvent: Duration = .seconds(10),
            betweenEvents: Duration = .seconds(15)
        ) {
            self.firstEvent = firstEvent
            self.betweenEvents = betweenEvents
        }
    }

    private let endpoint: URL
    private let session: URLSession
    private let timeouts: Timeouts
    private let encoder: WireRequestEncoder
    private let decoder = WireEventDecoder()

    public init(baseURL: URL,
                session: URLSession? = nil,
                timeouts: Timeouts = Timeouts(),
                encoder: WireRequestEncoder = WireRequestEncoder())
    {
        endpoint = baseURL.appending(path: APIEndpoint.explain.path)
        self.session = session ?? Self.makeSession()
        self.timeouts = timeouts
        self.encoder = encoder
    }

    public static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral

        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData

        return URLSession(configuration: configuration)
    }

    public func bodySize(for request: ExplainRequest) throws -> Int {
        try encoder.body(for: request).count
    }

    public func explain(_ request: ExplainRequest) -> AsyncThrowingStream<ExplainEvent, Error> {
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: ExplainEvent.self)

        let task = Task {
            do {
                try await run(request, continuation: continuation)
                continuation.finish()
            } catch {
                if Task.isCancelled {
                    continuation.finish()
                } else {
                    continuation.finish(throwing: Self.map(error))
                }
            }
        }

        continuation.onTermination = { _ in task.cancel() }

        return stream
    }
}

private extension HTTPExplainService {
    private enum APIEndpoint {
        case explain

        var path: String {
            switch self {
            case .explain: "v1/explain"
            }
        }
    }

    private func run(
        _ request: ExplainRequest,
        continuation: AsyncThrowingStream<ExplainEvent, any Error>.Continuation
    ) async throws {
        let urlRequest = try makeURLRequest(for: request)

        let activity = ActivityClock(firstEvent: timeouts.firstEvent, betweenEvents: timeouts.betweenEvents)

        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask { try await self.readStream(urlRequest, into: continuation, activity: activity) }
            group.addTask { try await self.watchTimeouts(activity) }

            _ = try await group.next()

            group.cancelAll()
        }
    }

    private func makeURLRequest(for request: ExplainRequest) throws -> URLRequest {
        var urlRequest = URLRequest(url: endpoint)

        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("text/event-stream", forHTTPHeaderField: "Accept")

        do {
            urlRequest.httpBody = try encoder.body(for: request)
        } catch {
            throw ExplainError.invalidRequest
        }

        return urlRequest
    }

    private func readStream(
        _ urlRequest: URLRequest,
        into continuation: AsyncThrowingStream<ExplainEvent, any Error>.Continuation,
        activity: ActivityClock
    ) async throws {
        let (bytes, response) = try await session.bytes(for: urlRequest)

        guard let http = response as? HTTPURLResponse else { throw ExplainError.serverBusy }
        if let error = HTTPStatusMapper.error(forStatus: http.statusCode) {
            throw error
        }

        for try await line in bytes.lines {
            switch try decoder.decode(line: line) {
            case let .event(explainEvent):
                await activity.eventReceived()
                continuation.yield(explainEvent)
                if case .done = explainEvent {
                    return
                }
            case let .failure(explainError):
                throw explainError
            case .ignored:
                continue
            }
        }
        throw ExplainError.interrupted
    }

    private static func map(_ error: Error) -> ExplainError {
        if let explainError = error as? ExplainError {
            return explainError
        }

        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff,
                 .cannotFindHost, .dnsLookupFailed:
                return .noNetwork
            case .timedOut:
                return .timeout
            case .networkConnectionLost:
                return .interrupted
            default:
                return .serverBusy
            }
        }

        if error is WireDecodeError {
            return .interrupted
        }

        return .serverBusy
    }

    private func watchTimeouts(_ activity: ActivityClock) async throws {
        while !Task.isCancelled {
            let deadline = await activity.deadline

            if ContinuousClock.now >= deadline {
                throw ExplainError.timeout
            }

            do {
                try await Task.sleep(until: deadline, clock: ContinuousClock())
            } catch {
                return
            }
        }
    }
}

private actor ActivityClock {
    private(set) var deadline: ContinuousClock.Instant
    private let betweenEvents: Duration

    init(firstEvent: Duration, betweenEvents: Duration) {
        deadline = ContinuousClock.now + firstEvent
        self.betweenEvents = betweenEvents
    }

    func eventReceived() {
        deadline = ContinuousClock.now + betweenEvents
    }
}
