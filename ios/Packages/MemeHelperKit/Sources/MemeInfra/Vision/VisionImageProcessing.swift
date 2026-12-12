//
//  VisionImageProcessing.swift
//  MemeHelperKit
//
//  Created by Egor Geniberg on 07.12.2026.
//

import Foundation
import Vision
import ImageIO
import MemeCore

public struct VisionImageProcessing: ImageProcessing {
    
    public init() {}
    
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
        request.recognitionLanguages = ["ru-RU", "en-US"]
        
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
            
                print("Word: \(substring)")
                print("Range: \(range)")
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
        redactions: [RedactionRegion]
    ) async throws -> Data {
        throw ImageProcessingError.notImplemented
    }
}
