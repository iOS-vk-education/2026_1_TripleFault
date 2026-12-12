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
import CoreGraphics
import UniformTypeIdentifiers

public struct VisionImageProcessing: ImageProcessing {
    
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
        redactions: [RedactionRegion]
    ) async throws -> Data {
        // Декодирование исходного изображения
        guard
            let imageSource = CGImageSourceCreateWithData(
                analysis.normalizedJPEG as CFData,
                nil
            ),
            let cgImage = CGImageSourceCreateImageAtIndex(
                imageSource,
                0,
                nil
            )
        else {
            throw ImageProcessingError.unreadableImage
        }
        
        let originalWidth = cgImage.width
        let originalHeight = cgImage.height
        
        // Вычисление размера итогового изображения
        let maxSide = CGFloat(config.maxImageSide)
        guard maxSide > 0 else {
            throw ImageProcessingError.processingFailed
        }
        
        let scale = min(
            1.0,
            maxSide / CGFloat(max(originalWidth, originalHeight))
        )
        
        let width = max(1, Int((CGFloat(originalWidth) * scale).rounded(.down)))
        let height = max(1, Int((CGFloat(originalHeight) * scale).rounded(.down)))
        
        // Создание new bitmap context
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw ImageProcessingError.processingFailed
        }
        
        context.interpolationQuality = .high
        
        // Отрисовка исходного изображения
        context.draw(
            cgImage,
            in: CGRect(
                x: 0,
                y: 0,
                width: CGFloat(width),
                height: CGFloat(height)
            )
        )
        
        // Закрашивание выбранных областей
        context.setFillColor(
            red: 0,
            green: 0,
            blue: 0,
            alpha: 1
        )
        
        for region in redactions where region.isEnabled {
            let box = region.box
            
            // Перевод нормализованных координат в пиксели
            let minX = CGFloat(box.x) * CGFloat(width)
            let minY = CGFloat(box.y) * CGFloat(height)
            let boxWidth = CGFloat(box.width) * CGFloat(width)
            let boxHeight = CGFloat(box.height) * CGFloat(height)
            
            // Запас вокруг распознанного текста
            let padding = max(2, min(6, min(boxWidth, boxHeight) * 0.15))
            
            let rect = CGRect(
                x: minX - padding,
                y: CGFloat(height) - minY - boxHeight - padding,
                width: boxWidth + padding * 2,
                height: boxHeight + padding * 2
            )
            
            // Ограничение прямоугольника по границам изображения
            let clippedRect = rect.intersection(
                CGRect(
                    x: 0,
                    y: 0,
                    width: CGFloat(width),
                    height: CGFloat(height)
                )
            )
            
            guard !clippedRect.isNull, !clippedRect.isEmpty else {
                continue
            }
            
            context.fill(clippedRect)
        }
        
        // Получение измененного изображения
        guard let outputImage = context.makeImage() else {
            throw ImageProcessingError.processingFailed
        }
        
        // Создание нового jpeg без исходных метаданных
        let outputData = NSMutableData()
        
        guard let destination = CGImageDestinationCreateWithData(
            outputData,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            throw ImageProcessingError.processingFailed
        }
        
        CGImageDestinationAddImage(
            destination,
            outputImage,
            [
                kCGImageDestinationLossyCompressionQuality:
                    config.jpegQuality
            ] as CFDictionary
        )
        
        guard CGImageDestinationFinalize(destination) else {
            throw ImageProcessingError.processingFailed
        }
        
        return outputData as Data
    }
}
