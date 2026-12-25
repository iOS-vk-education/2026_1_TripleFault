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
        } catch {
            errorMessage = ErrorPresenter.message(for: error)
        }
    }

    public func delete(at offsets: IndexSet) async {
        let ids = offsets.map { entries[$0].id }
        for id in ids {
            try? await manage.delete(id: id)
        }
        await reload()
    }

    public func open(_ entry: HistoryEntry) {
        let card = CardViewModel(title: entry.explanation.title, completed: entry.explanation, manage: manage)
        card.preview = entry.thumbnailJPEG
        selected = CardRoute(id: entry.id, viewModel: card)
    }
}
