import Foundation

public enum EntryKind: String, Sendable {
    case phrase
    case screenshot
}

/// Запись истории.
public struct HistoryEntry: Sendable, Equatable, Identifiable {
    public let createdAt: Date
    public let kind: EntryKind
    public let language: Language
    public let normalizedKey: String
    public let fingerprint: Fingerprint?
    public let thumbnailJPEG: Data?
    public let explanation: Explanation
    public var isFavorite: Bool
    public var isDisputed: Bool

    public var id: UUID {
        explanation.id
    }

    public init(
        createdAt: Date = Date(),
        kind: EntryKind,
        language: Language,
        normalizedKey: String,
        fingerprint: Fingerprint? = nil,
        thumbnailJPEG: Data? = nil,
        explanation: Explanation,
        isFavorite: Bool = false,
        isDisputed: Bool = false
    ) {
        self.createdAt = createdAt
        self.kind = kind
        self.language = language
        self.normalizedKey = normalizedKey
        self.fingerprint = fingerprint
        self.thumbnailJPEG = thumbnailJPEG
        self.explanation = explanation
        self.isFavorite = isFavorite
        self.isDisputed = isDisputed
    }
}
