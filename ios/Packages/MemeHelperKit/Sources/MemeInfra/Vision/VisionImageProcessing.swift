//
//  VisionImageProcessing.swift
//  MemeHelperKit
//
//  Created by Egor Geniberg on 07.12.2026.
//

import CoreGraphics
import Foundation
import ImageIO
import MemeCore
import UniformTypeIdentifiers
import Vision

public struct VisionImageProcessing: ImageProcessing {
    private let config: PipelineConfig

    public init(config: PipelineConfig = .default) {
        self.config = config
    }

    public func analyze(_ imageData: Data) async throws -> ImageAnalysis {
        // ImageIO применяет ориентацию ещё до Vision. OCR и превью видят один кадр.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: config.ocrMaxSide,
        ]
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw ImageProcessingError.unreadableImage }

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = config.ocrLanguages

        let handler = VNImageRequestHandler(
            cgImage: cgImage,
            options: [:]
        )

        try Task.checkCancellation()
        try handler.perform([request])
        try Task.checkCancellation()

        let observations = request.results ?? []

        var lines: [RecognizedLine] = []

        for observation in observations {
            guard let candidate = observation.topCandidates(1).first else {
                continue
            }

            let visionBox = observation.boundingBox

            let box = MemeCore.NormalizedRect(
                x: visionBox.minX,
                y: 1 - visionBox.maxY,
                width: visionBox.width,
                height: visionBox.height
            )

            var words: [RecognizedWord] = []

            candidate.string.enumerateSubstrings(
                in: candidate.string.startIndex ..< candidate.string.endIndex,
                options: .byWords
            ) { substring, range, _, _ in
                guard let substring, let wordBox = try? candidate.boundingBox(for: range) else {
                    return
                }

                let rect = wordBox.boundingBox

                let normalizedWordBox = MemeCore.NormalizedRect(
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
                words: words,
                confidence: candidate.confidence
            )

            lines.append(line)
        }

        return try ImageAnalysis(
            normalizedJPEG: jpeg(cgImage, quality: 0.94),
            lines: lines,
            fingerprint: ImageFingerprint.make(cgImage) ?? Fingerprint(revision: 0, vector: []),
            suggestedCrop: suggestedCrop(for: cgImage, lines: lines)
        )
    }

    /// Не обрезаем автоматически подпись или объект на краю экрана.
    /// Если Vision не нашёл объект, оставляем полный кадр.
    private func suggestedCrop(for image: CGImage, lines: [RecognizedLine]) -> MemeCore.NormalizedRect {
        let request = VNGenerateAttentionBasedSaliencyImageRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return .full
        }
        guard let objects = request.results?.first?.salientObjects, !objects.isEmpty else { return .full }
        var frame = CGRect.null
        for object in objects {
            let r = object.boundingBox
            frame = frame.union(CGRect(x: r.minX, y: 1 - r.maxY, width: r.width, height: r.height))
        }
        for line in lines {
            let r = line.box
            frame = frame.union(CGRect(x: r.x, y: r.y, width: r.width, height: r.height))
        }
        frame = frame.insetBy(dx: -0.035, dy: -0.035)
            .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard frame.width > 0.25, frame.height > 0.25 else { return .full }
        return MemeCore.NormalizedRect(x: frame.minX, y: frame.minY, width: frame.width, height: frame.height)
    }

    public func renderForSending(
        _ analysis: ImageAnalysis,
        redactions: [RedactionRegion],
        crop: MemeCore.NormalizedRect, manualMasks: [MemeCore.NormalizedRect]
    ) async throws -> Data {
        // Декодирование исходного изображения
        guard
            let imageSource = CGImageSourceCreateWithData(
                analysis.normalizedJPEG as CFData,
                nil
            ),
            let original = CGImageSourceCreateImageAtIndex(
                imageSource,
                0,
                nil
            )
        else {
            throw ImageProcessingError.unreadableImage
        }

        try Task.checkCancellation()
        let sourceWidth = CGFloat(original.width)
        let sourceHeight = CGFloat(original.height)
        let frame = CGRect(x: crop.x * sourceWidth, y: crop.y * sourceHeight,
                           width: crop.width * sourceWidth, height: crop.height * sourceHeight)
            .integral.intersection(CGRect(x: 0, y: 0, width: sourceWidth, height: sourceHeight))
        guard !frame.isEmpty, let cgImage = original.cropping(to: frame) else {
            throw ImageProcessingError.processingFailed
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

        context.interpolationQuality = CGInterpolationQuality.high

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

        let boxes = redactions.filter(\.isEnabled).map(\.box) + manualMasks
        for box in boxes where box.intersects(crop) {
            // Рамки хранятся относительно полной картинки. Сдвигаем их в новый кадр.
            let minX = (CGFloat(box.x) * sourceWidth - frame.minX) * CGFloat(width) / frame.width
            let minY = (CGFloat(box.y) * sourceHeight - frame.minY) * CGFloat(height) / frame.height
            let boxWidth = CGFloat(box.width) * sourceWidth * CGFloat(width) / frame.width
            let boxHeight = CGFloat(box.height) * sourceHeight * CGFloat(height) / frame.height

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

        return try jpeg(outputImage, quality: config.jpegQuality)
    }

    private func jpeg(_ outputImage: CGImage, quality: Double) throws -> Data {
        // Кодируем только пиксели, без словаря метаданных исходного файла.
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
                    quality,
            ] as CFDictionary
        )

        guard CGImageDestinationFinalize(destination) else {
            throw ImageProcessingError.processingFailed
        }

        return outputData as Data
    }
}
