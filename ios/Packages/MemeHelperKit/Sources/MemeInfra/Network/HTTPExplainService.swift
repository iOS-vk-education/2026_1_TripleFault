import Foundation
import MemeCore

public struct HTTPExplainService: ExplainService {
    private let endpoint: URL
    
    public init(baseURL: URL) {
        self.endpoint = baseURL.appendingPathComponent("v1/explain")
    }

    public func explain(_ request: ExplainRequest) -> AsyncThrowingStream<ExplainEvent, Error> {
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: ExplainEvent.self)
        
        let task = Task {
            do {
                var urlRequest = URLRequest(url: endpoint)
                urlRequest.httpMethod = "POST"
                urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
                urlRequest.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                urlRequest.httpBody = try WireRequestEncoder().body(for: request)
                
                let (bytes, response) = try await URLSession.shared.bytes(for: urlRequest)
                
                guard let http = response as? HTTPURLResponse else { throw ExplainError.serverBusy }
                if let error = HTTPStatusMapper.error(forStatus: http.statusCode) { throw error }
                
                for try await line in bytes.lines {
                    switch try WireEventDecoder().decode(line: line) {
                    case .event(let explainEvent):
                        continuation.yield(explainEvent)
                        if case .done = explainEvent {
                            continuation.finish()
                            return
                        }
                    case .failure(let explainError):
                        throw explainError
                    case .ignored:
                        continue
                    }
                }
                throw ExplainError.interrupted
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
