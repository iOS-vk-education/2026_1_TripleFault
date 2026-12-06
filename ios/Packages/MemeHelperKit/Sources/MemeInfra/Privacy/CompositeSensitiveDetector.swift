import MemeCore

/// Объединяет несколько детекторов; при пересечении побеждает тот, что указан раньше.
/// TODO: подключить сюда реальный детектор имен.
public struct CompositeSensitiveDetector: SensitiveDetecting {
    private let detectors: [any SensitiveDetecting]

    public init(detectors: [any SensitiveDetecting]) {
        self.detectors = detectors
    }

    public func detect(in text: String) -> [SensitiveMatch] {
        var result: [SensitiveMatch] = []
        for detector in detectors {
            for match in detector.detect(in: text)
                where !result.contains(where: { $0.span.overlaps(match.span) })
            {
                result.append(match)
            }
        }
        return result.sorted { $0.span.start < $1.span.start }
    }
}
