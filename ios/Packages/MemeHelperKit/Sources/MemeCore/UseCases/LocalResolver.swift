import Foundation

/// Локальный поиск до обращения к сети: сначала ЛБЗ, затем история.
/// Объяснение, помеченное пользователем как "Неверно", из истории не используется.
/// Поиск ведётся только на языке `language`.
struct LocalResolver: Sendable {
    let knowledge: any KnowledgeLookup
    let history: any HistoryRepository
    let language: Language

    func resolve(phrase key: String) async throws -> Explanation? {
        guard !key.isEmpty else { return nil }
        if let hit = await knowledge.find(normalizedPhrase: key, language: language) {
            let entry = HistoryEntry(
                kind: .phrase, language: language, normalizedKey: key, explanation: hit
            )
            try? await history.save(entry)
            return hit
        }
        if let entry = try await history.find(normalizedKey: key, language: language),
           !entry.isDisputed
        {
            return entry.explanation.withProvenance(.history)
        }
        return nil
    }

    func resolve(fingerprint: Fingerprint) async throws -> Explanation? {
        if let hit = await knowledge.find(fingerprint: fingerprint, language: language) {
            let entry = HistoryEntry(
                kind: .screenshot, language: language, normalizedKey: "",
                fingerprint: fingerprint, explanation: hit
            )
            try? await history.save(entry)
            return hit
        }
        if let entry = try await history.find(fingerprint: fingerprint, language: language),
           !entry.isDisputed
        {
            return entry.explanation.withProvenance(.history)
        }
        return nil
    }
}
