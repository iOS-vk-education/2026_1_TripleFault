import Foundation
import MemeCore

// TODO: мок, удалить после полноценной реализации.
public struct FakeImageProcessing: ImageProcessing {
    public init() {}

    public func analyze(_ imageData: Data) async throws -> ImageAnalysis {
        let lines = [
            Self.makeLine("Анна: позвони мне +7 912 345-67-89", row: 0),
            Self.makeLine("моя почта anna.petrova@example.com", row: 1),
            Self.makeLine("ну ты кринж конечно", row: 2),
        ]
        return ImageAnalysis(
            normalizedJPEG: imageData,
            lines: lines,
            fingerprint: Fingerprint(revision: 0, vector: [0, 0, 0, 0])
        )
    }

    public func renderForSending(
        _ analysis: ImageAnalysis,
        redactions _: [RedactionRegion]
    ) async throws -> Data {
        analysis.normalizedJPEG
    }

    private static func makeLine(_ text: String, row: Int) -> RecognizedLine {
        let chars = Array(text)
        let total = Double(max(chars.count, 1))
        let y = 0.1 + Double(row) * 0.1
        var words: [RecognizedWord] = []
        var index = 0
        while index < chars.count {
            if chars[index] == " " {
                index += 1
                continue
            }
            var end = index
            while end < chars.count, chars[end] != " " {
                end += 1
            }
            let box = NormalizedRect(
                x: Double(index) / total, y: y,
                width: Double(end - index) / total, height: 0.08
            )
            words.append(
                RecognizedWord(
                    text: String(chars[index ..< end]),
                    span: TextSpan(start: index, length: end - index),
                    box: box
                )
            )
            index = end
        }
        return RecognizedLine(
            text: text,
            box: NormalizedRect(x: 0, y: y, width: 1, height: 0.08),
            words: words
        )
    }
}
