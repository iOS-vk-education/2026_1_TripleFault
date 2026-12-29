import Foundation

/// Операции над историей и избранным для слоя представления.
public struct ManageHistoryUseCase: Sendable {
    private let history: any HistoryRepository

    public init(history: any HistoryRepository) {
        self.history = history
    }

    public func list() async throws -> [HistoryEntry] {
        try await history.entries().sorted { $0.createdAt > $1.createdAt }
    }

    public func entry(id: UUID) async throws -> HistoryEntry? {
        try await history.entry(id: id)
    }

    public func delete(id: UUID) async throws {
        try await history.delete(id: id)
    }

    public func setFavorite(id: UUID, _ value: Bool) async throws {
        try await history.setFavorite(id: id, value)
    }

    public func markDisputed(id: UUID) async throws {
        try await history.markDisputed(id: id)
    }
}
