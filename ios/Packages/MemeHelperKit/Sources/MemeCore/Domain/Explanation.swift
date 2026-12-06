import Foundation

// MARK: - Provenance

/// Откуда взято объяснение.
public enum Provenance: String, Sendable {
    case localKnowledge
    case history
    case ai
}

// MARK: - Origin

/// Происхождение мема.
public struct Origin: Sendable, Equatable {
    public let text: String?
    public let source: SourceLink?

    public init(text: String? = nil, source: SourceLink? = nil) {
        self.text = text
        self.source = source
    }

    /// происхождение подтверждено, только если есть проверенная ссылка.
    public var isConfirmed: Bool {
        source != nil
    }
}

// MARK: - Explanation

/// Готовая карточка объяснения.
public struct Explanation: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let title: String
    public let meaning: String
    public let joke: String
    public let usage: String
    public let origin: Origin
    public let replies: [String]
    public let provenance: Provenance

    public init(
        id: UUID = UUID(),
        title: String,
        meaning: String,
        joke: String,
        usage: String,
        origin: Origin = Origin(),
        replies: [String],
        provenance: Provenance
    ) {
        self.id = id
        self.title = title
        self.meaning = meaning
        self.joke = joke
        self.usage = usage
        self.origin = origin
        self.replies = replies
        self.provenance = provenance
    }

    public func withProvenance(_ provenance: Provenance) -> Explanation {
        Explanation(
            id: id, title: title, meaning: meaning, joke: joke, usage: usage,
            origin: origin, replies: replies, provenance: provenance
        )
    }
}
