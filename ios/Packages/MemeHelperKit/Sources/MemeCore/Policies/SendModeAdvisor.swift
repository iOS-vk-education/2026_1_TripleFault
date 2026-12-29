/// Автоподбор режима отправки: если текста достаточно и он занимает заметную
/// часть кадра, картинка не отправляется.
public struct SendModeAdvisor: Sendable {
    private let config: PipelineConfig

    public init(config: PipelineConfig = .default) {
        self.config = config
    }

    public func suggest(for lines: [RecognizedLine]) -> SendMode {
        let characters = lines.reduce(0) { $0 + $1.text.count }
        let coverage = lines.reduce(0.0) { $0 + $1.box.area }
        let enough = lines.count >= 6 && characters >= config.textOnlyMinCharacters
            && coverage >= config.textOnlyMinCoverage
        return enough ? .textOnly : .imageAndText
    }
}
