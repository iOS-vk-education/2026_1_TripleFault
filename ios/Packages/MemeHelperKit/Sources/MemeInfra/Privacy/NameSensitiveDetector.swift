import Foundation
import MemeCore
import NaturalLanguage

public struct NameSensitiveDetector: SensitiveDetecting {
    private let minimumWordLength: Int
    private let requiresCapitalization: Bool
    private let excludedWords: Set<String>

    public init(minimumWordLength: Int = 2,
                requiresCapitalization: Bool = true,
                excludedWords: Set<String> = [])
    {
        self.minimumWordLength = minimumWordLength
        self.requiresCapitalization = requiresCapitalization
        let calendarAndUI: Set<String> = [
            "mon", "tue", "wed", "thu", "fri", "sat", "sun", "monday", "tuesday",
            "wednesday", "thursday", "friday", "saturday", "sunday", "am", "pm",
            "jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "sept", "oct", "nov", "dec",
            "january", "february", "march", "april", "june", "july", "august", "september",
            "october", "november", "december", "read", "seen", "today", "yesterday",
            "imessage", "message", "me", "сегодня", "вчера", "прочитано", "доставлено"
        ]
        self.excludedWords = calendarAndUI.union(excludedWords.map { TextNormalizer.normalize($0) })
    }

    public static func supportsNameRecognition(for language: NLLanguage) -> Bool {
        NLTagger.availableTagSchemes(for: .word, language: language).contains(.nameType)
    }

    public static func language(for text: String) -> NLLanguage {
        let hasCyrillic = text.unicodeScalars.contains { (0x0400 ... 0x04FF).contains($0.value) }

        return hasCyrillic ? .russian : .english
    }

    public func detect(in text: String) -> [SensitiveMatch] {
        guard !text.isEmpty else { return [] }

        let language = Self.language(for: text)
        guard Self.supportsNameRecognition(for: language) else { return [] }

        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text

        let whole = text.startIndex ..< text.endIndex
        tagger.setLanguage(language, range: whole)

        var matches: [SensitiveMatch] = []
        let options: NLTagger.Options = [.omitWhitespace, .omitPunctuation, .omitOther, .joinNames]

        tagger.enumerateTags(in: whole, unit: .word, scheme: .nameType, options: options) { tag, range in
            if tag == .personalName, isPlausibleName(text[range]) {
                matches.append(SensitiveMatch(kind: .personName, span: Self.span(of: range, in: text)))
            }
            return true
        }

        return matches
    }

    private func isPlausibleName(_ fragment: Substring) -> Bool {
        let words = fragment.split(whereSeparator: { $0.isWhitespace })
        guard !words.isEmpty else { return false }

        return words.contains { word in
            guard !excludedWords.contains(TextNormalizer.normalize(String(word))) else { return false }
            guard word.count >= minimumWordLength, !word.contains(where: \.isNumber) else { return false }

            return !requiresCapitalization || word.first?.isUppercase == true
        }
    }

    private static func span(of range: Range<String.Index>, in text: String) -> TextSpan {
        let start = text.distance(from: text.startIndex, to: range.lowerBound)
        let length = text.distance(from: range.lowerBound, to: range.upperBound)

        return TextSpan(start: start, length: length)
    }
}
