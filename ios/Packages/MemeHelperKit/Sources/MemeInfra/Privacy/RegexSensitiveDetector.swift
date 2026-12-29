import Foundation
import MemeCore

/// Поиск чувствительных фрагментов без ML: номера карт (с проверкой Луна),
/// телефоны, ссылки и e-mail никнеймы вида @имя.
public struct RegexSensitiveDetector: SensitiveDetecting {
    public init() {}

    public func detect(in text: String) -> [SensitiveMatch] {
        // Порядок задаёт приоритет при пересечениях: сначала карты, затем телефоны и ссылки.
        var candidates: [SensitiveMatch] = []
        candidates += cardNumbers(in: text)
        candidates += dataDetectorMatches(in: text)
        candidates += handles(in: text)

        var result: [SensitiveMatch] = []
        for candidate in candidates where !result.contains(where: { $0.span.overlaps(candidate.span) }) {
            result.append(candidate)
        }
        return result.sorted { $0.span.start < $1.span.start }
    }

    private func cardNumbers(in text: String) -> [SensitiveMatch] {
        guard let regex = try? NSRegularExpression(pattern: #"(?:\d[ -]?){12,18}\d"#) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        var found: [SensitiveMatch] = []
        for match in regex.matches(in: text, range: range) {
            guard let swiftRange = Range(match.range, in: text) else { continue }
            let digits = text[swiftRange].filter(\.isNumber)
            guard (13 ... 19).contains(digits.count), Self.luhnValid(String(digits)) else { continue }
            found.append(SensitiveMatch(kind: .cardNumber, span: Self.span(of: swiftRange, in: text)))
        }
        return found
    }

    private func dataDetectorMatches(in text: String) -> [SensitiveMatch] {
        let types: NSTextCheckingResult.CheckingType = [.phoneNumber, .link]
        guard let detector = try? NSDataDetector(types: types.rawValue) else { return [] }
        var found: [SensitiveMatch] = []
        let range = NSRange(text.startIndex..., in: text)
        detector.enumerateMatches(in: text, options: [], range: range) { result, _, _ in
            guard let result, let swiftRange = Range(result.range, in: text) else { return }
            let kind: SensitiveKind = if result.resultType == .phoneNumber {
                .phone
            } else if result.url?.scheme?.lowercased() == "mailto" {
                .email
            } else {
                .link
            }
            found.append(SensitiveMatch(kind: kind, span: Self.span(of: swiftRange, in: text)))
        }
        return found
    }

    private func handles(in text: String) -> [SensitiveMatch] {
        guard let regex = try? NSRegularExpression(
            pattern: #"(?<![\p{L}\p{N}_.@])@[\p{L}\p{N}_]{3,32}"#
        ) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        var found: [SensitiveMatch] = []
        for match in regex.matches(in: text, range: range) {
            guard let swiftRange = Range(match.range, in: text) else { continue }
            found.append(SensitiveMatch(kind: .handle, span: Self.span(of: swiftRange, in: text)))
        }
        // В заголовке чата @ часто рисуется отдельной иконкой.
        if found.isEmpty, let range = text.range(
            of: #"^\s*[\p{L}\p{N}]{2,}(?:_[\p{L}\p{N}]+)+(?=\s*(?:$|\d{1,2}[/.:]))"#,
            options: .regularExpression
        ) {
            found.append(SensitiveMatch(kind: .handle, span: Self.span(of: range, in: text)))
        }
        return found
    }

    private static func span(of range: Range<String.Index>, in text: String) -> TextSpan {
        let start = text.distance(from: text.startIndex, to: range.lowerBound)
        let length = text.distance(from: range.lowerBound, to: range.upperBound)
        return TextSpan(start: start, length: length)
    }

    private static func luhnValid(_ digits: String) -> Bool {
        var sum = 0
        var doubleIt = false
        for character in digits.reversed() {
            guard let value = character.wholeNumberValue else { return false }
            var digit = value
            if doubleIt {
                digit *= 2
                if digit > 9 {
                    digit -= 9
                }
            }
            sum += digit
            doubleIt.toggle()
        }
        return sum % 10 == 0
    }
}
