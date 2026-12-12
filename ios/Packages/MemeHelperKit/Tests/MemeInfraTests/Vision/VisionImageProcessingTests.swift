//
//  VisionImageProcessingTests.swift
//  MemeHelperKit
//
//  Created by Egor Geniberg on 07.12.2026.
//


import XCTest
import MemeCore
import MemeInfra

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

            print("\n--- \(imageName) ---")
            for line in analysis.lines {
                print(line.text)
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

        for entry in chatEntries {
            print("\n\(entry.fileName)")

            for label in entry.sensitive ?? [] {
                print("\(label.kind): \(label.text)")
            }
        }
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
}
