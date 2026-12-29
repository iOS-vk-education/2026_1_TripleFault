import CoreGraphics
import CoreML
import Foundation
import ImageIO
import MemeCore
import Vision

enum ImageFingerprint {
    /// Один и тот же алгоритм для файлов базы и фото пользователя.
    static func make(_ image: CGImage) -> Fingerprint? {
        let request = VNGenerateImageFeaturePrintRequest()
        request.revision = VNGenerateImageFeaturePrintRequestRevision2
        #if targetEnvironment(simulator)
            // На симуляторе Vision может не создать контекст для вычислений по умолчанию.
            if let stages = try? request.supportedComputeStageDevices {
                for device in stages[.main] ?? [] {
                    if case .cpu = device {
                        request.setComputeDevice(device, for: .main)
                        break
                    }
                }
            }
        #endif

        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return nil
        }
        guard let result = request.results?.first,
              result.elementType == .float, result.elementCount > 0,
              result.data.count == result.elementCount * MemoryLayout<Float>.size
        else { return nil }

        // Vision выдаёт Data. Копируем её в обычный массив для поиска и SwiftData.
        var values = [Float](repeating: 0, count: result.elementCount)
        _ = values.withUnsafeMutableBytes { bytes in result.data.copyBytes(to: bytes) }
        guard values.allSatisfy(\.isFinite) else { return nil }

        #if targetEnvironment(simulator)
            // Разные изображения могут получить одинаковые признаки Vision.
            // Для симулятора добавляем 64 яркости и отмечаем другой формат вектора.
            guard let brightness = brightnessGrid(image) else { return nil }
            return Fingerprint(revision: 1000 + request.revision, vector: values + brightness)
        #else
            return Fingerprint(revision: request.revision, vector: values)
        #endif
    }

    #if targetEnvironment(simulator)
        private static func brightnessGrid(_ image: CGImage) -> [Float]? {
            guard let context = CGContext(
                data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 8,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return nil }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: 8, height: 8))
            guard let data = context.data else { return nil }
            let pixels = data.assumingMemoryBound(to: UInt8.self)
            return (0 ..< 64).map { Float(pixels[$0]) / 255 }
        }
    #endif

    // Эталон и снимок проходят один и тот же расчёт.

    static func reference(at url: URL) -> Fingerprint? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: PipelineConfig.default.ocrMaxSide,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        return make(image)
    }
}
