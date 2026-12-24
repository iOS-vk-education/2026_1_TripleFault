import Foundation

public struct NormalizedRect: Sendable, Equatable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    // Все рамки заданы в долях исходного кадра, начало координат слева сверху.
    public static let full = NormalizedRect(x: 0, y: 0, width: 1, height: 1)

    public func intersects(_ b: Self) -> Bool {
        x < b.x + b.width && x + width > b.x && y < b.y + b.height && y + height > b.y
    }

    public func contains(_ b: Self) -> Bool {
        x <= b.x && y <= b.y && x + width >= b.x + b.width && y + height >= b.y + b.height
    }

    public var area: Double {
        width * height
    }

    public func union(_ other: NormalizedRect) -> NormalizedRect {
        let minX = min(x, other.x)
        let minY = min(y, other.y)
        let maxX = max(x + width, other.x + other.width)
        let maxY = max(y + height, other.y + other.height)
        return NormalizedRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}

public struct TextSpan: Sendable, Equatable {
    public let start: Int
    public let length: Int

    public init(start: Int, length: Int) {
        self.start = start
        self.length = length
    }

    public var end: Int {
        start + length
    }

    public func overlaps(_ other: TextSpan) -> Bool {
        start < other.end && other.start < end
    }
}

public struct RecognizedWord: Sendable, Equatable {
    public let text: String
    /// Положение слова внутри `RecognizedLine.text`.
    public let span: TextSpan
    public let box: NormalizedRect

    public init(text: String, span: TextSpan, box: NormalizedRect) {
        self.text = text
        self.span = span
        self.box = box
    }
}

public struct RecognizedLine: Sendable, Equatable {
    public let text: String
    public let box: NormalizedRect
    public let words: [RecognizedWord]
    public let confidence: Float

    public init(text: String, box: NormalizedRect, words: [RecognizedWord], confidence: Float = 1) {
        self.text = text
        self.box = box
        self.words = words
        self.confidence = confidence
    }
}

/// Отпечаток изображения.
public struct Fingerprint: Sendable, Equatable {
    public let revision: Int
    public let vector: [Float]

    public init(revision: Int, vector: [Float]) {
        self.revision = revision
        self.vector = vector
    }

    /// Евклидово расстояние. nil, если отпечатки несравнимы.
    public func distance(to other: Fingerprint) -> Float? {
        guard revision == other.revision,
              vector.count == other.vector.count,
              !vector.isEmpty else { return nil }
        var sum: Float = 0
        for index in 0 ..< vector.count {
            let diff = vector[index] - other.vector[index]
            sum += diff * diff
        }
        return sum.squareRoot()
    }
}

/// Результат локального анализа скриншота.
public struct ImageAnalysis: Sendable, Equatable {
    /// JPEG после поворота по ориентации, масштабирования и удаления исходных метаданных.
    public let normalizedJPEG: Data
    public let lines: [RecognizedLine]
    public let fingerprint: Fingerprint

    public let suggestedCrop: NormalizedRect

    public init(normalizedJPEG: Data, lines: [RecognizedLine], fingerprint: Fingerprint,
                suggestedCrop: NormalizedRect = .full) {
        self.suggestedCrop = suggestedCrop
        self.normalizedJPEG = normalizedJPEG
        self.lines = lines
        self.fingerprint = fingerprint
    }
}

public enum SensitiveKind: String, Sendable {
    case phone
    case email
    case link
    case handle
    case cardNumber
    case personName
}

public struct SensitiveMatch: Sendable, Equatable {
    public let kind: SensitiveKind
    public let span: TextSpan

    public init(kind: SensitiveKind, span: TextSpan) {
        self.kind = kind
        self.span = span
    }
}

/// Область замазывания. Пользователь может отключить автоматическую область (`isEnabled`).
public struct RedactionRegion: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let lineIndex: Int
    public let span: TextSpan
    public let kind: SensitiveKind
    public let box: NormalizedRect
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        lineIndex: Int,
        span: TextSpan,
        kind: SensitiveKind,
        box: NormalizedRect,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.lineIndex = lineIndex
        self.span = span
        self.kind = kind
        self.box = box
        self.isEnabled = isEnabled
    }
}

public enum SendMode: Sendable, Equatable, Hashable {
    case textOnly
    case imageAndText
}

/// Материал, который уйдёт с телефона.
public struct PreparedMaterial: Sendable, Equatable {
    public let mode: SendMode
    /// Распознанный текст после замазывания.
    public let text: String
    /// Замазанное и сжатое изображение; nil в режиме "Только текст".
    public let jpeg: Data?
    public let redactedCount: Int

    public init(mode: SendMode, text: String, jpeg: Data?, redactedCount: Int) {
        self.mode = mode
        self.text = text
        self.jpeg = jpeg
        self.redactedCount = redactedCount
    }
}

/// Параметры конвейера.
public struct PipelineConfig: Sendable, Equatable {
    public var templateThreshold: Float = 0.26
    public var historyThreshold: Float = 0.055
    public var ocrMaxSide = 2048
    public var maxImageSide: Int
    public var jpegQuality: Double
    public var textOnlyMinCharacters: Int
    public var textOnlyMinCoverage: Double
    public var ocrLanguages: [String]

    public init(
        maxImageSide: Int = 1024,
        jpegQuality: Double = 0.7,
        textOnlyMinCharacters: Int = 90,
        textOnlyMinCoverage: Double = 0.055,
        ocrLanguages: [String] = ["ru-RU", "en-US"]
    ) {
        self.maxImageSide = maxImageSide
        self.jpegQuality = jpegQuality
        self.textOnlyMinCharacters = textOnlyMinCharacters
        self.textOnlyMinCoverage = textOnlyMinCoverage
        self.ocrLanguages = ocrLanguages
    }

    public static let `default` = PipelineConfig()
}

public enum ImageProcessingError: Error, Sendable, Equatable {
    case unreadableImage
    case processingFailed
    case notImplemented
}
