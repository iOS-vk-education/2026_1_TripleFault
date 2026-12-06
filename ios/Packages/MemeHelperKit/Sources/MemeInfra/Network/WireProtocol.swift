import Foundation
import MemeCore

public struct WireRequestEncoder: Sendable {
    private let appVersion: String

    public init(appVersion: String = "0.1") {
        self.appVersion = appVersion
    }

    public func body(for request: ExplainRequest) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.keyEncodingStrategy = .convertToSnakeCase
        return try encoder.encode(WireBody(request: request, appVersion: appVersion))
    }
}

private extension WireRequestEncoder {
    struct WireBody: Encodable {
        let installID: UUID
        let requestID: UUID
        let language: String
        let appVersion: String
        let mode: String
        let text: String
        let image: String?
        let context: String?
        let regenerate: Bool?

        init(request: ExplainRequest, appVersion: String) {
            self.installID = request.installID
            self.requestID = request.requestID
            self.language = request.language.code
            self.appVersion = appVersion
            self.mode = request.mode.wireValue
            self.context = request.context
            self.regenerate = request.regenerate ? true : nil

            switch request.payload {
            case let .phrase(text), let .textOnly(text):
                self.text = text
                self.image = nil
            case let .imageAndText(jpeg, text):
                self.text = text
                self.image = jpeg.base64EncodedString()
            }
        }
    }
}

private extension RequestMode {
    var wireValue: String {
        switch self {
        case .phrase: "phrase"
        case .textOnly: "text_only"
        case .imageAndText: "image_and_text"
        }
    }
}

public enum WireItem: Equatable, Sendable {
    case event(ExplainEvent)
    case failure(ExplainError)
    case ignored
}

public enum WireDecodeError: Error, Equatable, Sendable {
    case malformedJSON
}

/// Разбор одной строки потока SSE.
public struct WireEventDecoder: Sendable {
    public init() {}

    public func decode(line: String) throws -> WireItem {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        
        if trimmed.isEmpty || trimmed.hasPrefix(":") {
            return .ignored
        }
        
        guard trimmed.hasPrefix("data:") else { return .ignored }

        let payload = trimmed.dropFirst("data:".count).trimmingCharacters(in: .whitespaces)
        guard let data = payload.data(using: .utf8) else {
            throw WireDecodeError.malformedJSON
        }

        do {
            return try JSONDecoder().decode(WireEnvelope.self, from: data).item
        } catch {
            throw WireDecodeError.malformedJSON
        }
    }
}

private extension WireEventDecoder {
    enum EventType: String {
        case confidence, delta, source, done, error
    }

    enum WireConfidence: String, Decodable {
        case high, low

        var domain: Confidence {
            switch self {
            case .high: .high
            case .low: .low
            }
        }
    }
    
    enum WireCardSection: String {
        case meaning
        case joke
        case usage
        case origin
        case reply1
        case reply2

        var domain: CardSection {
            switch self {
            case .meaning: .meaning
            case .joke: .joke
            case .usage: .usage
            case .origin: .origin
            case .reply1: .reply1
            case .reply2: .reply2
            }
        }
    }

    enum WireErrorCode: String {
        case refused, empty
    }

    struct ConfidencePayload: Decodable {
        let value: WireConfidence
    }

    struct DeltaPayload: Decodable {
        let section: String
        let text: String
    }

    struct SourcePayload: Decodable {
        let url: String?
        let title: String?
    }

    struct ErrorPayload: Decodable {
        let code: String?
    }

    struct WireEnvelope: Decodable {
        let item: WireItem

        private enum CodingKeys: String, CodingKey {
            case type
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            let rawType = try container.decode(String.self, forKey: .type)

            guard let type = EventType(rawValue: rawType) else {
                item = .ignored
                return
            }

            switch type {
            case .confidence:
                let payload = try ConfidencePayload(from: decoder)
                item = .event(.confidence(payload.value.domain))

            case .delta:
                let payload = try DeltaPayload(from: decoder)
                if let section = WireCardSection(rawValue: payload.section)?.domain {
                    item = .event(.delta(section, payload.text))
                } else {
                    item = .ignored
                }

            case .source:
                let payload = try SourcePayload(from: decoder)
                if let url = payload.url, let link = SourceLink(urlString: url, title: payload.title) {
                    item = .event(.source(link))
                } else {
                    item = .ignored
                }

            case .done:
                item = .event(.done)

            case .error:
                let payload = try ErrorPayload(from: decoder)
                switch payload.code.flatMap(WireErrorCode.init(rawValue:)) {
                case .refused: item = .failure(.refused)
                case .empty: item = .failure(.emptyResponse)
                case nil: item = .failure(.serverBusy)
                }
            }
        }
    }
}

public enum HTTPStatusMapper {
    /// nil для успешных кодов.
    public static func error(forStatus status: Int) -> ExplainError? {
        switch status {
        case 200 ..< 300: nil
        case 400: .invalidRequest
        case 413: .payloadTooLarge
        case 429: .rateLimited
        default: .serverBusy
        }
    }
}
