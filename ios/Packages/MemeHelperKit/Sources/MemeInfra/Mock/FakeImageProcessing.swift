import Foundation
import MemeCore
import Vision
import ImageIO

// TODO: мок, удалить после полноценной реализации.
public struct FakeImageProcessing: ImageProcessing {
    private let config: PipelineConfig
    
    public init(config: PipelineConfig = .default) {
        self.config = config
    }
    

    public func analyze(_ imageData: Data) async throws -> ImageAnalysis {
        let imageSource = CGImageSourceCreateWithData(
            imageData as CFData,
            nil
        )
        
        guard
            let imageSource,
            let cgImage = CGImageSourceCreateImageAtIndex(
                imageSource,
                0,
                nil
            )
                else {
            throw ImageProcessingError.unreadableImage
        }
        
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = config.ocrLanguages
        
        let handler = VNImageRequestHandler(
            cgImage: cgImage,
            options: [:]
        )
        
        try handler.perform([request])
        
        let observations = request.results ?? []
        
        var lines: [RecognizedLine] = []
        
        for observation in observations {
            guard let candidate = observation.topCandidates(1).first else {
                continue
            }
            
            let visionBox = observation.boundingBox
            
            let box = NormalizedRect(
                x: visionBox.minX,
                y: 1 - visionBox.maxY,
                width: visionBox.width,
                height: visionBox.height
            )
            
            var words: [RecognizedWord] = []
            
            candidate.string.enumerateSubstrings(
                in: candidate.string.startIndex..<candidate.string.endIndex,
                options: .byWords
            ) { substring, range, _, _ in
                guard let substring else {
                    return
                }
                
                guard let wordBox = try? candidate.boundingBox(for: range) else {
                    return
                }
                
                let rect = wordBox.boundingBox
                
                let normalizedWordBox = NormalizedRect(
                    x: rect.minX,
                    y: 1 - rect.maxY,
                    width: rect.width,
                    height: rect.height
                )
                
                let span = TextSpan(
                    start: candidate.string.distance(
                        from: candidate.string.startIndex,
                        to: range.lowerBound
                    ),
                    length: candidate.string.distance(
                        from: range.lowerBound,
                        to: range.upperBound
                    )
                )
                
                let word = RecognizedWord(
                    text: substring,
                    span: span,
                    box: normalizedWordBox
                )
                
                words.append(word)
            }
            
            let line = RecognizedLine(
                text: candidate.string,
                box: box,
                words: words
            )
            
            lines.append(line)
        }
        
        return ImageAnalysis(
            normalizedJPEG: imageData,
            lines: lines,
            fingerprint: Fingerprint(
                revision: 0,
                vector: []
            )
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
