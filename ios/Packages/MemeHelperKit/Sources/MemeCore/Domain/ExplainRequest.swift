import Foundation

public enum RequestMode: Sendable, Equatable {
    case phrase
    case textOnly
    case imageAndText
}

/// Запрос к ИИ.
public struct ExplainRequest: Sendable, Equatable {
    public enum Payload: Sendable, Equatable {
        case phrase(String)
        case textOnly(String)
        case imageAndText(jpeg: Data, text: String)
    }

    public enum Limits {
        public static let maxTextLength = 4000
        public static let maxContextLength = 500
    }

    public let installID: UUID
    public let requestID: UUID
    public let language: Language
    public let payload: Payload
    public let context: String?
    public let regenerate: Bool

    public init(
        installID: UUID,
        payload: Payload,
        language: Language,
        context: String? = nil,
        regenerate: Bool = false,
        requestID: UUID = UUID()
    ) throws {
        switch payload {
        case let .phrase(text), let .textOnly(text):
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, text.count <= Limits.maxTextLength else {
                throw ExplainError.invalidRequest
            }
        case let .imageAndText(jpeg, text):
            guard !jpeg.isEmpty, text.count <= Limits.maxTextLength else {
                throw ExplainError.invalidRequest
            }
        }
        if let context, context.count > Limits.maxContextLength {
            throw ExplainError.invalidRequest
        }
        self.installID = installID
        self.requestID = requestID
        self.language = language
        self.payload = payload
        self.context = context
        self.regenerate = regenerate
    }

    public var mode: RequestMode {
        switch payload {
        case .phrase: .phrase
        case .textOnly: .textOnly
        case .imageAndText: .imageAndText
        }
    }
}
