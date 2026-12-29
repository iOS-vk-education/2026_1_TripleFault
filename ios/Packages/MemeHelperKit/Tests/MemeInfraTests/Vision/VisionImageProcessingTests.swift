//
//  VisionImageProcessingTests.swift
//  MemeHelperKit
//
//  Created by Egor Geniberg on 07.12.2026.
//


import XCTest
import MemeCore
import MemeInfra
import CoreGraphics
import CoreFoundation
import ImageIO
import UniformTypeIdentifiers

private struct DatasetEntry: Decodable {
    let fileName: String
    let kind: String
    let sensitive: [SensitiveLabel]?
    let expectedMode: String

    enum CodingKeys: String, CodingKey {
        case fileName = "file:"
        case kind
        case sensitive
        case expectedMode
    }
}

private struct SensitiveLabel: Decodable {
    let kind: String
    let text: String
}

final class VisionImageProcessingTests: XCTestCase {

    // Тест предоставленных скринов
    func testAnalyzeScreenshot() async throws {
        let imageNames = [
            "01-chat-phone_email",
            "02-chat-link_nickname",
            "03-chat-phone_link",
            "04-chat-link_nickname",
            "05-chat-link_email"
        ]

        let imageProcessing = VisionImageProcessing()

        for imageName in imageNames {
            let imageURL = try XCTUnwrap(
                Bundle.module.url(
                    forResource: imageName,
                    withExtension: "png"
                ),
                "Не найден файл \(imageName)"
            )

            let imageData = try Data(contentsOf: imageURL)
            let analysis = try await imageProcessing.analyze(imageData)

            XCTAssertFalse(
                analysis.lines.isEmpty,
                "\(imageName): не распознано ни одной строки"
            )

            for line in analysis.lines {
                XCTAssertFalse(line.text.isEmpty)

                for word in line.words {
                    XCTAssertFalse(word.text.isEmpty)

                    XCTAssertGreaterThanOrEqual(word.box.x, 0)
                    XCTAssertGreaterThanOrEqual(word.box.y, 0)
                    XCTAssertLessThanOrEqual(word.box.x + word.box.width, 1.001)
                    XCTAssertLessThanOrEqual(word.box.y + word.box.height, 1.001)
                }
            }
        }
    }
    
    // Декодирование JSON-файла
    func testLoadDataset() throws {
        let url = try XCTUnwrap(
            Bundle.module.url(
                forResource: "labels",
                withExtension: "json"
            )
        )

        let data = try Data(contentsOf: url)
        let entries = try JSONDecoder().decode(
            [DatasetEntry].self,
            from: data
        )

        let chatEntries = entries.filter { $0.kind == "chat" }

        XCTAssertEqual(chatEntries.count, 5)
    }
    
    // Тест чувствительных данных
    func testSensitiveDataRecognition() async throws {
        let labelsURL = try XCTUnwrap(
            Bundle.module.url(forResource: "labels", withExtension: "json")
        )

        let labelsData = try Data(contentsOf: labelsURL)
        let entries = try JSONDecoder().decode(
            [DatasetEntry].self,
            from: labelsData
        )

        let processor = VisionImageProcessing()

        for entry in entries where entry.kind == "chat" {
            let imageName = (entry.fileName as NSString).deletingPathExtension

            let imageURL = try XCTUnwrap(
                Bundle.module.url(forResource: imageName, withExtension: "png"),
                "Image not found: \(entry.fileName)"
            )

            let imageData = try Data(contentsOf: imageURL)
            let analysis = try await processor.analyze(imageData)

            let recognizedText = analysis.lines
                .map(\.text)
                .joined()
                .lowercased()
                .filter { !$0.isWhitespace }

            for label in entry.sensitive ?? [] {
                let expectedText = label.text
                    .lowercased()
                    .filter { !$0.isWhitespace }

                XCTAssertTrue(
                    recognizedText.contains(expectedText),
                    """
                    Failed to recognize \(label.kind): \(label.text)
                    Image: \(entry.fileName)
                    Recognized text: \(recognizedText)
                    """
                )
            }
        }
    }
    
    func testRenderForSendingRedactsPixels() async throws {
        let width = 100
        let height = 100
        
        // Создание белого тестового изображения
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        
        context.setFillColor(
            red: 1, green: 1, blue: 1, alpha: 1
        )
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        
        let image = context.makeImage()!
        
        let output = NSMutableData()
        let destination = CGImageDestinationCreateWithData(
            output,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        )!
        
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        
        let analysis = ImageAnalysis(
            normalizedJPEG: output as Data,
            lines: [],
            fingerprint: Fingerprint(revision: 0, vector: [])
        )
        
        // 1-я область включена, 2-я отключена
        let enabledRegion = RedactionRegion(
            lineIndex: 0,
            span: TextSpan(start: 0, length: 5),
            kind: .phone,
            box: NormalizedRect(x: 0.1, y: 0.1, width: 0.3, height: 0.3)
        )
        
        let disabledRegion = RedactionRegion(
            lineIndex: 0,
            span: TextSpan(start: 5, length: 5),
            kind: .email,
            box: NormalizedRect(x: 0.6, y: 0.6, width: 0.3, height: 0.3),
            isEnabled: false
        )
        
        let sut = VisionImageProcessing()
        let result = try await sut.renderForSending(
            analysis,
            redactions: [enabledRegion, disabledRegion]
        )
        
        let source = CGImageSourceCreateWithData(result as CFData, nil)!
        let rendered = CGImageSourceCreateImageAtIndex(source, 0, nil)!
        
        XCTAssertEqual(rendered.width, width)
        XCTAssertEqual(rendered.height, height)
        
        // Проверка на то, стал ли пиксель в enabledRegion черным
        let data = rendered.dataProvider!.data!
        let bytes = CFDataGetBytePtr(data)!
        let bytesPerPixel = rendered.bitsPerPixel / 8
        let bytesPerRow = rendered.bytesPerRow
        
        let enabledOffset = 20 * bytesPerRow + 20 * bytesPerPixel
        XCTAssertLessThan(Int(bytes[enabledOffset]), 30)
        XCTAssertLessThan(Int(bytes[enabledOffset + 1]), 30)
        XCTAssertLessThan(Int(bytes[enabledOffset + 2]), 30)
        
        // Проверка на то, остался ли пиксель в disabledRegion белым
        let disabledOffset = 70 * bytesPerRow + 70 * bytesPerPixel
        XCTAssertGreaterThan(Int(bytes[disabledOffset]), 220)
        XCTAssertGreaterThan(Int(bytes[disabledOffset + 1]), 220)
        XCTAssertGreaterThan(Int(bytes[disabledOffset + 2]), 220)
    }
    
    func testRedactionPipelineOnRealScreenshot() async throws {
        let labelsURL = try XCTUnwrap(
            Bundle.module.url(forResource: "labels", withExtension: "json")
        )
        let labelsData = try Data(contentsOf: labelsURL)
        let entries = try JSONDecoder().decode(
            [DatasetEntry].self,
            from: labelsData
        )
        
        let processor = VisionImageProcessing()
        let planner = RedactionPlanner(detector: RegexSensitiveDetector())
        
        // Чтение RGB-пикселя изображения
        func pixel(
            in image: CGImage,
            x: Int,
            y: Int
        ) -> (Int, Int, Int)? {
            guard
                x >= 0, x < image.width,
                y >= 0, y < image.height,
                let data = image.dataProvider?.data,
                let bytes = CFDataGetBytePtr(data)
            else {
                return nil
            }
            
            let bytesPerPixel = image.bitsPerPixel / 8
            let offset = y * image.bytesPerRow + x * bytesPerPixel
            
            return (
                Int(bytes[offset]),
                Int(bytes[offset + 1]),
                Int(bytes[offset + 2])
            )
        }
        
        var verified = false
        
        for entry in entries where entry.kind == "chat" {
            let imageName = (entry.fileName as NSString).deletingPathExtension
            
            guard let imageURL = Bundle.module.url(
                forResource: imageName,
                withExtension: "png"
            ) else {
                continue
            }
            
            let imageData = try Data(contentsOf: imageURL)
            let analysis = try await processor.analyze(imageData)
            
            let regions = planner.plan(for: analysis.lines)
                .filter(\.isEnabled)
            
            guard !regions.isEmpty else {
                continue
            }
            
            let result = try await processor.renderForSending(
                analysis,
                redactions: regions
            )
            
            let originalSource = try XCTUnwrap(
                CGImageSourceCreateWithData(
                    analysis.normalizedJPEG as CFData,
                    nil
                )
            )
            let original = try XCTUnwrap(
                CGImageSourceCreateImageAtIndex(originalSource, 0, nil)
            )
            
            let resultSource = try XCTUnwrap(
                CGImageSourceCreateWithData(result as CFData, nil)
            )
            let rendered = try XCTUnwrap(
                CGImageSourceCreateImageAtIndex(resultSource, 0, nil)
            )
            
            var changedPixels = 0
            
            for region in regions {
                let box = region.box
                
                // Проверка сетки точек внутри области
                for xFraction in [0.2, 0.4, 0.6, 0.8] {
                    for yFraction in [0.2, 0.4, 0.6, 0.8] {
                        let normalizedX = box.x + box.width * xFraction
                        let normalizedY = box.y + box.height * yFraction
                        
                        let originalX = Int(normalizedX * Double(original.width))
                        let originalY = Int(normalizedY * Double(original.height))
                        
                        let renderedX = Int(normalizedX * Double(rendered.width))
                        let renderedY = Int(normalizedY * Double(rendered.height))
                        
                        guard
                            let before = pixel(
                                in: original,
                                x: originalX,
                                y: originalY
                            ),
                            let after = pixel(
                                in: rendered,
                                x: renderedX,
                                y: renderedY
                            )
                        else {
                            continue
                        }
                        
                        let beforeBrightness = (before.0 + before.1 + before.2) / 3
                        let afterBrightness = (after.0 + after.1 + after.2) / 3
                        
                        /* Поиск пикселей, ставших из белых
                            черными после обработки */
                        if beforeBrightness > 180 && afterBrightness < 80 {
                            changedPixels += 1
                        }
                    }
                }
            }
            
            if changedPixels >= 2 {
                verified = true
                break
            }
        }
        
        XCTAssertTrue(
            verified,
            "Не удалось подтвердить замазывание чувствительной области на реальном скриншоте"
        )
    }
}
