import Foundation

public struct ExplainPhraseUseCase: Sendable {
    private let resolver: LocalResolver
    private let runner: ExplainRunner
    private let identity: any InstallIdentityProviding
    private let language: Language

    public init(
        knowledge: any KnowledgeLookup,
        history: any HistoryRepository,
        service: any ExplainService,
        identity: any InstallIdentityProviding,
        language: Language
    ) {
        self.language = language
        resolver = LocalResolver(knowledge: knowledge, history: history, language: language)
        runner = ExplainRunner(service: service, history: history)
        self.identity = identity
    }

    /// - Parameters:
    ///   - context: уточнение пользователя; при его наличии локальный поиск пропускается.
    ///   - regenerate: повтор после "Неверно"; всегда идёт на сервер.
    public func execute(
        phrase: String,
        context: String? = nil,
        regenerate: Bool = false
    ) -> AsyncThrowingStream<ExplainProgress, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let key = TextNormalizer.normalize(phrase)
                    if !regenerate, context == nil,
                       let local = try await resolver.resolve(phrase: key)
                    {
                        continuation.yield(.completed(local))
                        continuation.finish()
                        return
                    }
                    let request = try ExplainRequest(
                        installID: identity.installID(),
                        payload: .phrase(phrase),
                        language: language,
                        context: context,
                        regenerate: regenerate
                    )
                    let stream = runner.run(
                        request: request,
                        title: phrase,
                        kind: .phrase,
                        normalizedKey: key,
                        fingerprint: nil,
                        thumbnailJPEG: nil
                    )
                    for try await progress in stream {
                        continuation.yield(progress)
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
}
