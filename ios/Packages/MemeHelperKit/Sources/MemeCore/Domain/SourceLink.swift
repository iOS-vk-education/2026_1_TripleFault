import Foundation

/// Проверенная ссылка на источник происхождения мема.
public struct SourceLink: Sendable, Equatable {
    public let url: URL
    public let title: String?

    public init?(urlString: String, title: String? = nil) {
        guard
            let url = URL(string: urlString),
            url.scheme?.lowercased() == "https",
            let host = url.host, !host.isEmpty
        else { return nil }
        self.url = url
        self.title = title
    }
}
