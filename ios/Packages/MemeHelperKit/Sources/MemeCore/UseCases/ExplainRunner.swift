import Foundation

/// Общая часть сценариев: превращает поток событий сервиса в поток прогресса,
/// собирает карточку и сохраняет её в историю.
struct ExplainRunner: Sendable {
    let service: any ExplainService
    let history: any HistoryRepository

    func run(
        request: ExplainRequest,
        title: String,
        kind: EntryKind,
        normalizedKey: String,
        fingerprint: Fingerprint?,
        thumbnailJPEG: Data?
    ) -> AsyncThrowingStream<ExplainProgress, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var draft = ExplanationDraft()
                    for try await event in service.explain(request) {
                        draft.apply(event)
                        if case .confidence(.low) = event {
                            continuation.yield(.needsContext)
                            continuation.finish()
                            return
                        }
                        if case .delta = event {
                            continuation.yield(.draft(draft))
                        }
                        if case .done = event {
                            break
                        }
                    }
                    guard draft.isFinished else { throw ExplainError.interrupted }
                    guard let explanation = draft.finalized(title: title) else {
                        throw ExplainError.emptyResponse
                    }
                    try Task.checkCancellation()
                    let entry = HistoryEntry(
                        kind: kind,
                        language: request.language,
                        normalizedKey: normalizedKey,
                        fingerprint: fingerprint,
                        thumbnailJPEG: thumbnailJPEG,
                        explanation: explanation
                    )
                    try? await history.save(entry)
                    continuation.yield(.completed(explanation))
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
