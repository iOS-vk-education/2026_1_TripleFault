import Foundation

/// Состояние подготовки скриншота к отправке.
public struct ScreenshotSession: Sendable, Equatable {
    public let analysis: ImageAnalysis
    public var regions: [RedactionRegion]
    public var mode: SendMode
    public var originalBytes = 0
    public var crop: NormalizedRect = .full
    public var manualMasks: [NormalizedRect] = []

    public init(analysis: ImageAnalysis, regions: [RedactionRegion], mode: SendMode) {
        self.analysis = analysis
        self.regions = regions
        self.mode = mode
    }
}

public enum ScreenshotAnalysisOutcome: Sendable, Equatable {
    /// Совпадение в ЛБЗ или истории.
    case resolvedLocally(Explanation, ScreenshotSession)
    case needsSending(ScreenshotSession)
}

public struct AnalyzeScreenshotUseCase: Sendable {
    private let imageProcessing: any ImageProcessing
    private let resolver: LocalResolver
    private let planner: RedactionPlanner
    private let advisor: SendModeAdvisor

    public init(
        imageProcessing: any ImageProcessing,
        detector: any SensitiveDetecting,
        knowledge: any KnowledgeLookup,
        history: any HistoryRepository,
        language: Language,
        config: PipelineConfig = .default
    ) {
        self.imageProcessing = imageProcessing
        resolver = LocalResolver(knowledge: knowledge, history: history, language: language)
        planner = RedactionPlanner(detector: detector)
        advisor = SendModeAdvisor(config: config)
    }

    public func execute(imageData: Data) async throws -> ScreenshotAnalysisOutcome {
        let analysis = try await imageProcessing.analyze(imageData)
        var session = ScreenshotSession(
            analysis: analysis,
            regions: planner.plan(for: analysis.lines),
            mode: advisor.suggest(for: analysis.lines)
        )
        session.originalBytes = imageData.count
        if !analysis.fingerprint.vector.isEmpty,
           let local = try await resolver.resolve(fingerprint: analysis.fingerprint)
        {
            return .resolvedLocally(local, session)
        }
        return .needsSending(session)
    }
}

/// Собирает материал, который уйдёт с телефона.
public struct PrepareScreenshotUseCase: Sendable {
    private let imageProcessing: any ImageProcessing

    public init(imageProcessing: any ImageProcessing) {
        self.imageProcessing = imageProcessing
    }

    public func execute(session: ScreenshotSession) async throws -> PreparedMaterial {
        let text = RedactionPlanner.maskedText(
            lines: session.analysis.lines, regions: session.regions,
            crop: session.crop, manualMasks: session.manualMasks
        )
        let redactedCount = session.regions.filter { $0.isEnabled && $0.box.intersects(session.crop) }.count
            + session.manualMasks.filter { $0.intersects(session.crop) }.count
        switch session.mode {
        case .textOnly:
            return PreparedMaterial(mode: .textOnly, text: text, jpeg: nil, redactedCount: redactedCount)
        case .imageAndText:
            let jpeg = try await imageProcessing.renderForSending(
                session.analysis, redactions: session.regions,
                crop: session.crop, manualMasks: session.manualMasks
            )
            return PreparedMaterial(mode: .imageAndText, text: text, jpeg: jpeg, redactedCount: redactedCount)
        }
    }
}

public struct ExplainScreenshotUseCase: Sendable {
    private let runner: ExplainRunner
    private let identity: any InstallIdentityProviding
    private let language: Language

    public init(
        history: any HistoryRepository,
        service: any ExplainService,
        identity: any InstallIdentityProviding,
        language: Language
    ) {
        self.language = language
        runner = ExplainRunner(service: service, history: history)
        self.identity = identity
    }

    public func bodySize(for material: PreparedMaterial) throws -> Int {
        try runner.service.bodySize(for: makeRequest(material, context: nil, regenerate: false))
    }

    private func makeRequest(
        _ material: PreparedMaterial, context: String?, regenerate: Bool
    ) throws -> ExplainRequest {
        let payload: ExplainRequest.Payload = switch material.mode {
        case .textOnly: .textOnly(material.text)
        case .imageAndText: .imageAndText(jpeg: material.jpeg ?? Data(), text: material.text)
        }
        return try ExplainRequest(installID: identity.installID(), payload: payload,
                                  language: language, context: context, regenerate: regenerate)
    }

    public func execute(
        session: ScreenshotSession,
        material: PreparedMaterial,
        context: String? = nil,
        regenerate: Bool = false
    ) -> AsyncThrowingStream<ExplainProgress, Error> {
        do {
            let request = try makeRequest(material, context: context, regenerate: regenerate)
            let firstLine = material.text
                .split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: true)
                .first.map(String.init) ?? ""
            let title = firstLine.isEmpty ? "Скриншот" : String(firstLine.prefix(60)) // TODO: fix ru hardcode
            return runner.run(
                request: request,
                title: title,
                kind: .screenshot,
                normalizedKey: TextNormalizer.normalize(material.text),
                fingerprint: session.crop == .full ? session.analysis.fingerprint : nil,
                thumbnailJPEG: material.jpeg
            )
        } catch {
            return AsyncThrowingStream { $0.finish(throwing: error) }
        }
    }
}
