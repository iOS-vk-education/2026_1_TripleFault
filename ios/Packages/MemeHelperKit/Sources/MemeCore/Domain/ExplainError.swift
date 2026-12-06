/// Ошибки обращения к ИИ.
public enum ExplainError: Error, Sendable, Equatable {
    case invalidRequest
    case noNetwork
    case timeout
    case rateLimited
    case payloadTooLarge
    case serverBusy
    case refused
    case emptyResponse
    /// Поток оборвался до события `done`.
    case interrupted
}
