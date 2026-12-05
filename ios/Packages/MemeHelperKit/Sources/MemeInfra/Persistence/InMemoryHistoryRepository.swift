import Foundation
import MemeCore

// TODO: История в памяти, заменить на SwiftData-реализацию
public actor InMemoryHistoryRepository: HistoryRepository {
    private var storage: [HistoryEntry] = []
    private let fingerprintThreshold: Float

    public init(fingerprintThreshold: Float = 0.5) {
        self.fingerprintThreshold = fingerprintThreshold
    }

    public func save(_ entry: HistoryEntry) async throws {
        storage.removeAll { $0.id == entry.id }
        storage.append(entry)
    }

    public func entries() async throws -> [HistoryEntry] {
        storage
    }

    public func find(normalizedKey: String, language: Language) async throws -> HistoryEntry? {
        guard !normalizedKey.isEmpty else { return nil }
        return storage.last { $0.normalizedKey == normalizedKey && $0.language == language }
    }

    public func find(fingerprint: Fingerprint, language: Language) async throws -> HistoryEntry? {
        let threshold = fingerprintThreshold
        return storage.last { entry in
            guard entry.language == language,
                  let stored = entry.fingerprint,
                  let distance = stored.distance(to: fingerprint) else { return false }
            return distance <= threshold
        }
    }

    public func delete(id: UUID) async throws {
        storage.removeAll { $0.id == id }
    }

    public func setFavorite(id: UUID, _ value: Bool) async throws {
        guard let index = storage.firstIndex(where: { $0.id == id }) else { return }
        storage[index].isFavorite = value
    }

    public func markDisputed(id: UUID) async throws {
        guard let index = storage.firstIndex(where: { $0.id == id }) else { return }
        storage[index].isDisputed = true
    }
}
