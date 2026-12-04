import Foundation
import MemeCore

public struct WireRequestEncoder: Sendable {
    private let appVersion: String

    public init(appVersion: String = "0.1") {
        self.appVersion = appVersion
    }

    public func body(for request: ExplainRequest) throws -> Data {
        var json: [String: Any] = [
            "install_id": request.installID.uuidString,
            "request_id": request.requestID.uuidString,
            "language": request.language.code,
            "app_version": appVersion,
        ]
        switch request.payload {
        case let .phrase(text):
            json["mode"] = "phrase"
            json["text"] = text
        case let .textOnly(text):
            json["mode"] = "text_only"
            json["text"] = text
        case let .imageAndText(jpeg, text):
            json["mode"] = "image_and_text"
            json["text"] = text
            json["image"] = jpeg.base64EncodedString()
        }
        if let context = request.context {
            json["context"] = context
        }
        if request.regenerate {
            json["regenerate"] = true
        }
        return try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])
    }
}

public enum WireItem: Equatable {
    case event(ExplainEvent)
    case failure(ExplainError)
    case ignored
}

public enum WireDecodeError: Error, Equatable {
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
        guard
            let data = payload.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let type = object["type"] as? String
        else { throw WireDecodeError.malformedJSON }

        switch type {
        case "confidence":
            switch object["value"] as? String {
            case "high": return .event(.confidence(.high))
            case "low": return .event(.confidence(.low))
            default: throw WireDecodeError.malformedJSON
            }
        case "delta":
            guard
                let sectionName = object["section"] as? String,
                let text = object["text"] as? String
            else { throw WireDecodeError.malformedJSON }
            guard let section = CardSection(rawValue: sectionName) else { return .ignored }
            return .event(.delta(section, text))
        case "source":
            guard
                let urlString = object["url"] as? String,
                let link = SourceLink(urlString: urlString, title: object["title"] as? String)
            else { return .ignored }
            return .event(.source(link))
        case "done":
            return .event(.done)
        case "error":
            switch object["code"] as? String {
            case "refused": return .failure(.refused)
            case "empty": return .failure(.emptyResponse)
            default: return .failure(.serverBusy)
            }
        default:
            return .ignored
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
