/// Превращает найденные чувствительные фрагменты в области замазывания
/// и собирает текст с замаскированными фрагментами.
public struct RedactionPlanner: Sendable {
    private let detector: any SensitiveDetecting

    public init(detector: any SensitiveDetecting) {
        self.detector = detector
    }

    public func plan(for lines: [RecognizedLine]) -> [RedactionRegion] {
        var regions: [RedactionRegion] = []
        for (index, line) in lines.enumerated() {
            for match in detector.detect(in: line.text) {
                var box: NormalizedRect?
                for word in line.words where word.span.overlaps(match.span) {
                    if let current = box {
                        box = current.union(word.box)
                    } else {
                        box = word.box
                    }
                }
                regions.append(
                    RedactionRegion(
                        lineIndex: index,
                        span: match.span,
                        kind: match.kind,
                        box: box ?? line.box
                    )
                )
            }
        }
        return regions
    }

    /// Текст всех строк, где включённые области заменены на `placeholder`.
    public static func maskedText(
        lines: [RecognizedLine],
        regions: [RedactionRegion],
        crop: NormalizedRect = .full,
        manualMasks: [NormalizedRect] = [],
        placeholder: String = "[скрыто]" // TODO: fix ru hardcode
    ) -> String {
        var result: [String] = []
        for (index, line) in lines.enumerated() {
            // Не отправляем обрезанные строки. Даже для режима без картинки
            // прямоугольник скрывает весь задетый текст, включая знаки препинания.
            guard crop == .full || crop.contains(line.box) else { continue }
            if manualMasks.contains(where: { $0.intersects(line.box) }) {
                result.append(placeholder)
                continue
            }
            let spans = regions
                .filter { $0.isEnabled && $0.lineIndex == index }
                .map(\.span)
                .sorted { $0.start < $1.start }

            var merged: [TextSpan] = []
            for span in spans {
                if let last = merged.last, span.start <= last.end {
                    let end = max(last.end, span.end)
                    merged[merged.count - 1] = TextSpan(start: last.start, length: end - last.start)
                } else {
                    merged.append(span)
                }
            }

            let chars = Array(line.text)
            var output = ""
            var cursor = 0
            for span in merged {
                let start = min(max(span.start, cursor), chars.count)
                let end = min(max(span.end, start), chars.count)
                output += String(chars[cursor ..< start])
                if end > start {
                    output += placeholder
                }
                cursor = end
            }
            output += String(chars[cursor...])
            result.append(output)
        }
        return result.joined(separator: "\n")
    }
}
