import Foundation
import MemeCore
import Observation

@MainActor
@Observable
public final class CardViewModel {
    public enum State {
        case loading
        case streaming(ExplanationDraft)
        case done(Explanation)
        case needsContext
        case failed(String)
    }

    /// Источник прогресса. Параметр: уточнение контекста (nil при первом запуске).
    public typealias Source = @Sendable (_ context: String?) -> AsyncThrowingStream<ExplainProgress, Error>

    public let title: String
    public private(set) var state: State
    public var askAI: (() -> Void)?
    public var contextInput: String = ""

    @ObservationIgnored private let source: Source?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var hasStarted = false

    /// Карточка, заполняемая потоком.
    public init(title: String, source: @escaping Source) {
        self.title = title
        self.source = source
        state = .loading
    }

    /// Готовая карточка (локальный результат или запись истории).
    public init(title: String, completed: Explanation) {
        self.title = title
        source = nil
        state = .done(completed)
    }

    public func startIfNeeded() {
        guard !hasStarted else { return }
        start(context: nil)
    }

    public func retryWithContext() {
        let text = contextInput.trimmingCharacters(in: .whitespacesAndNewlines)
        start(context: text.isEmpty ? nil : text)
    }

    public func retry() {
        start(context: nil)
    }

    public func cancel() {
        task?.cancel()
        switch state {
        case .loading, .streaming:
            state = .failed(L10n.cardCancelled)
        default:
            break
        }
    }

    private func start(context: String?) {
        guard let source else { return }
        hasStarted = true
        task?.cancel()
        state = .loading
        task = Task { [weak self] in
            do {
                for try await progress in source(context) {
                    self?.apply(progress)
                }
            } catch is CancellationError {
                // Отмена обработана в cancel().
            } catch {
                self?.state = .failed(ErrorPresenter.message(for: error))
            }
        }
    }

    private func apply(_ progress: ExplainProgress) {
        switch progress {
        case let .draft(draft): state = .streaming(draft)
        case let .completed(explanation): state = .done(explanation)
        case .needsContext: state = .needsContext
        }
    }
}
