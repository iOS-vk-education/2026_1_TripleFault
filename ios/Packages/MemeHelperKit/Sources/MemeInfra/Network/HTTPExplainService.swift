import Foundation
import MemeCore

public struct HTTPExplainService: ExplainService {
    private let endpoint: URL
    private let session: URLSession
    private let encoder: WireRequestEncoder
    private let decoder = WireEventDecoder()
    
    public init(baseURL: URL,
                session: URLSession? = nil,
                encoder: WireRequestEncoder = WireRequestEncoder()) {
        self.endpoint = baseURL.appendingPathComponent("v1/explain")
        self.session = session ?? Self.makeSession()
        self.encoder = encoder
    }
    
    public static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral

        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        
        return URLSession(configuration: configuration)
    }
    
    public func explain(_ request: ExplainRequest) -> AsyncThrowingStream<ExplainEvent, Error> {
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: ExplainEvent.self)
        
        let task = Task {
            do {
                try await self.run(request, continuation: continuation)
                continuation.finish()
            }
            catch {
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
    
    private func run(_ request: ExplainRequest, continuation: AsyncThrowingStream<ExplainEvent, any Error>.Continuation) async throws {
        let urlRequest = try makeURLRequest(for: request)
        try await readStream(urlRequest, into: continuation)
    }
    
    private func makeURLRequest(for request: ExplainRequest) throws -> URLRequest {
        var urlRequest = URLRequest(url: endpoint)
        
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        
        do {
            urlRequest.httpBody = try WireRequestEncoder().body(for: request)
        }
        catch {
            throw ExplainError.invalidRequest
        }
        
        return urlRequest
    }
    
    private func readStream(_ urlRequest: URLRequest, into continuation: AsyncThrowingStream<ExplainEvent, any Error>.Continuation) async throws {
        let (bytes, response) = try await URLSession.shared.bytes(for: urlRequest)
        
        guard let http = response as? HTTPURLResponse else { throw ExplainError.serverBusy }
        if let error = HTTPStatusMapper.error(forStatus: http.statusCode) { throw error }
        
        for try await line in bytes.lines {
            switch try WireEventDecoder().decode(line: line) {
            case .event(let explainEvent):
                continuation.yield(explainEvent)
                if case .done = explainEvent { return }
            case .failure(let explainError):
                throw explainError
            case .ignored:
                continue
            }
        }
        throw ExplainError.interrupted
    }
    
    private static func map(_ error: Error) -> ExplainError {
        if let explainError = error as? ExplainError { return explainError }
        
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
        
        if error is WireDecodeError { return .interrupted }
        
        return .serverBusy
    }
}
