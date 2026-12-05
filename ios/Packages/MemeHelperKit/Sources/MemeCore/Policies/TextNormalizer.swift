import Foundation

/// Нормализация текста для поиска.
/// TODO: add localized support
public enum TextNormalizer {
    public static func normalize(_ text: String) -> String {
        let lowered = text.lowercased().replacingOccurrences(of: "ё", with: "е")
        let collapsed = lowered
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        var trimSet = CharacterSet.punctuationCharacters
        trimSet.formUnion(.symbols)
        trimSet.formUnion(.whitespacesAndNewlines)
        return collapsed.trimmingCharacters(in: trimSet)
    }
}
