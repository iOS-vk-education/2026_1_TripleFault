// MARK: - Confidence

/// Уверенность ИИ в объяснении.
public enum Confidence: Sendable, Equatable {
    case high
    case low
}

// MARK: - ExplainEvent

/// Событие ответа.
public enum ExplainEvent: Sendable, Equatable {
    case confidence(Confidence)
    case delta(CardSection, String)
    case source(SourceLink)
    case done
}
