import Foundation
import MemeCore
import Observation

// MARK: - CardRoute

public struct CardRoute: Identifiable {
    public let id: UUID
    public let viewModel: CardViewModel
}

// MARK: - HistoryViewModel

@MainActor
@Observable
public final class HistoryViewModel {
    public private(set) var entries: [HistoryEntry] = []
    public private(set) var errorMessage: String?
    public var selected: CardRoute?

    @ObservationIgnored private let manage: ManageHistoryUseCase

    public init(manage: ManageHistoryUseCase) {
        self.manage = manage
    }

    public func reload() async {
        do {
            entries = try await manage.list()
            errorMessage = nil
            errorMessage = nil
        } catch {
            errorMessage = ErrorPresenter.message(for: error)
        }
    }

    public func delete(_ entry: HistoryEntry) async {
        do {
            try await manage.delete(id: entry.id)
            await reload()
        } catch {
            errorMessage = "Не удалось удалить запись."
        }
    }

    public func toggleFavorite(_ entry: HistoryEntry) async {
        do {
            try await manage.setFavorite(id: entry.id, !entry.isFavorite)
            await reload()
        } catch {
            errorMessage = "Не удалось изменить избранное."
        }
    }

    public func open(_ entry: HistoryEntry) {
        let card = CardViewModel(title: entry.explanation.title, completed: entry.explanation, manage: manage)
        card.preview = entry.thumbnailJPEG
        selected = CardRoute(id: entry.id, viewModel: card)
    }
}
