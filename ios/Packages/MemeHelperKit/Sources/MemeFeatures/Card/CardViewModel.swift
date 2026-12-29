import Foundation
import MemeCore
import Observation

@MainActor @Observable
public final class CardViewModel {
    public enum State {
        case loading
        case streaming(ExplanationDraft)
        case done(Explanation)
        case needsContext
        case failed(ExplainError, ExplanationDraft?)
        case cancelled
    }

    public typealias Source = @Sendable (_ context: String?, _ regenerate: Bool)
        -> AsyncThrowingStream<ExplainProgress, Error>

    public let title: String
    public private(set) var state: State
    public var contextInput = ""
    public var askAI: (() -> Void)?
    public var backToEditor: (() -> Void)?
    public var preview: Data?
    public private(set) var entry: HistoryEntry?
    public private(set) var notice: String?
    public var canRequest: Bool {
        source != nil
    }

    private let manage: ManageHistoryUseCase
    private let source: Source?
    private var lastContext: String?
    private var regenerate = false
    @ObservationIgnored private var task: Task<Void, Never>?

    public init(title: String, manage: ManageHistoryUseCase, source: @escaping Source) {
        self.title = title
        self.manage = manage
        self.source = source
        state = .loading
    }

    public init(title: String, completed: Explanation, manage: ManageHistoryUseCase) {
        self.title = title
        self.manage = manage
        source = nil
        state = .done(completed)
    }

    public func startIfNeeded() async {
        if case let .done(answer) = state {
            await loadEntry(answer.id)
        } else if task == nil {
            start()
        }
    }

    public func retryWithContext() {
        let text = contextInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        lastContext = text
        start()
    }

    public func retry() {
        start()
    }

    public func requestAnotherAnswer() {
        if let askAI {
            askAI()
        } else {
            regenerate = true
            start()
        }
    }

    public func cancel() {
        task?.cancel()
        switch state {
        case .loading, .streaming: state = .cancelled
        default: break
        }
    }

    private func start() {
        guard let source else { return }
        task?.cancel()
        let stream = source(lastContext, regenerate)
        entry = nil
        notice = nil
        state = .loading
        task = Task { [weak self] in
            var partial: ExplanationDraft?
            do {
                for try await progress in stream {
                    guard !Task.isCancelled else { return }
                    switch progress {
                    case let .draft(draft):
                        partial = draft
                        self?.state = .streaming(draft)
                    case let .completed(answer):
                        self?.state = .done(answer)
                        await self?.loadEntry(answer.id)
                    case .needsContext:
                        self?.state = .needsContext
                    }
                }
            } catch {
                guard !Task.isCancelled else { return }
                self?.state = .failed(error as? ExplainError ?? .serverBusy, partial)
            }
        }
    }

    private func loadEntry(_ id: UUID) async {
        let result = try? await manage.entry(id: id)
        guard !Task.isCancelled, case let .done(answer) = state, answer.id == id else { return }
        entry = result
        if result == nil {
            notice = "Не удалось прочитать запись истории."
        }
    }

    public func toggleFavorite() async {
        guard var item = entry else { return }
        item.isFavorite.toggle()
        do {
            try await manage.setFavorite(id: item.id, item.isFavorite)
            if entry?.id == item.id {
                entry = item
            }
        } catch {
            notice = "Не удалось изменить избранное."
        }
    }

    public func dispute() async {
        guard var item = entry else { return }
        do {
            try await manage.markDisputed(id: item.id)
            item.isDisputed = true
            if entry?.id == item.id {
                entry = item
            }
        } catch {
            notice = "Не удалось сохранить отметку."
        }
    }
}
