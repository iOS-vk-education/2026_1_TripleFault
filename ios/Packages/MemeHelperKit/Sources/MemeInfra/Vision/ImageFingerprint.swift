import CoreGraphics
import CoreML
import Foundation
import ImageIO
import MemeCore
import Vision

enum ImageFingerprint {
    // Один и тот же алгоритм для файлов базы и фото пользователя.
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
        return Fingerprint(revision: request.revision, vector: values)
    }

    static func reference(at url: URL) -> Fingerprint? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: PipelineConfig.default.ocrMaxSide
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        return make(image)
    }
}
