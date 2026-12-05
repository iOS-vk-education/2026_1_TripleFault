import Foundation

/// Язык интерфейса и объяснений.
public struct Language: Sendable, Hashable {
    public let code: String

    public init(_ code: String) {
        self.code = code.lowercased()
    }

    public static let ru = Language("ru")
    public static let en = Language("en")

    /// Первый из языков системы, который есть в `supported`, иначе `fallback`.
    public static func system(
        supported: [Language],
        fallback: Language,
        preferred: [String] = Locale.preferredLanguages
    ) -> Language {
        for tag in preferred {
            guard let code = tag.split(separator: "-").first?.lowercased() else { continue }
            if let match = supported.first(where: { $0.code == code }) {
                return match
            }
        }
        return fallback
    }
}
