// MARK: - ExplanationDraft

/// Накопитель потокового ответа: применяет события и собирает готовую карточку.
public struct ExplanationDraft: Sendable, Equatable {
    public private(set) var confidence: Confidence?
    public private(set) var source: SourceLink?
    public private(set) var isFinished = false
    private var sections: [CardSection: String] = [:]

    public init() {}

    public mutating func apply(_ event: ExplainEvent) {
        switch event {
        case let .confidence(value):
            confidence = value
        case let .delta(section, text):
            sections[section, default: ""] += text
        case let .source(link):
            source = link
        case .done:
            isFinished = true
        }
    }

    public func text(for section: CardSection) -> String {
        sections[section] ?? ""
    }

    public func finalized(title: String) -> Explanation? {
        guard isFinished, confidence != .low else { return nil }
        let meaning = text(for: .meaning)
        guard !meaning.isEmpty else { return nil }
        let replies = [text(for: .reply1), text(for: .reply2)].filter { !$0.isEmpty }
        let originText = text(for: .origin)
        return Explanation(
            title: title,
            meaning: meaning,
            joke: text(for: .joke),
            usage: text(for: .usage),
            origin: Origin(text: originText.isEmpty ? nil : originText, source: source),
            replies: replies,
            provenance: .ai
        )
    }
}

// MARK: - ExplainProgress

/// Прогресс выполнения запроса для слоя представления.
public enum ExplainProgress: Sendable, Equatable {
    case draft(ExplanationDraft)
    case completed(Explanation)
    /// Низкая уверенность ИИ: нужно уточнение контекста.
    case needsContext
}
