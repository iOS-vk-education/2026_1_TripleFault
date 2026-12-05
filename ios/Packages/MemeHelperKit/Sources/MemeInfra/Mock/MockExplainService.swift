import Foundation
import MemeCore

// TODO: мок, удалить после полноценной реализации.
public struct MockExplainService: ExplainService {
    public enum Scenario: Sendable {
        case success
        case lowConfidence
        case rateLimited
        case interrupted
    }

    private let scenario: Scenario
    private let chunkDelay: Duration

    public init(scenario: Scenario = .success, chunkDelay: Duration = .milliseconds(150)) {
        self.scenario = scenario
        self.chunkDelay = chunkDelay
    }

    public func explain(_ request: ExplainRequest) -> AsyncThrowingStream<ExplainEvent, Error> {
        let scenario = scenario
        let delay = chunkDelay
        let described = Self.describe(request)
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    if scenario == .rateLimited {
                        throw ExplainError.rateLimited
                    }
                    if scenario == .lowConfidence {
                        continuation.yield(.confidence(.low))
                        continuation.yield(.done)
                        continuation.finish()
                        return
                    }
                    let script: [ExplainEvent] = [
                        .confidence(.high),
                        .delta(.meaning, "Это ответ-заглушка. "),
                        .delta(.meaning, described),
                        .delta(.joke, "Настоящий ИИ подключится позже, "),
                        .delta(.joke, "а поток уже идёт по кусочкам."),
                        .delta(.usage, "Нужен для отладки интерфейса без сервера."),
                        .delta(.origin, "Мем-заглушка."),
                        .delta(.reply1, "Понял, спасибо!"),
                        .delta(.reply2, "Ха-ха, забавно."),
                        .done,
                    ]
                    for (index, event) in script.enumerated() {
                        if scenario == .interrupted, index == 4 {
                            throw ExplainError.interrupted
                        }
                        try await Task.sleep(for: delay)
                        continuation.yield(event)
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static func describe(_ request: ExplainRequest) -> String {
        switch request.payload {
        case let .phrase(text):
            "Получена фраза: «\(text)»."
        case let .textOnly(text):
            "Режим «только текст», \(text.count) симв. Изображение не передавалось."
        case let .imageAndText(jpeg, text):
            "Режим «картинка и текст»: \(jpeg.count) байт изображения, \(text.count) симв. текста."
        }
    }
}
