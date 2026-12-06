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
                
                let (data, _) = try await URLSession.shared.data(for: urlRequest)
                
                let text = String(decoding: data, as: UTF8.self)
                for line in text.split(separator: "\n") {
                    if case let .event(event) = try WireEventDecoder().decode(line: String(line)) {
                        continuation.yield(event)
                    }
                }
                continuation.finish()
            }
            catch {
                continuation.finish(throwing: error)
            }
        }
        
        continuation.onTermination = { _ in task.cancel() }
        
        return stream
    }
}
