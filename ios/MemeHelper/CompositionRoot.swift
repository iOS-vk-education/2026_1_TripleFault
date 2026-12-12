import Foundation
import MemeCore
import MemeFeatures
import MemeInfra

@MainActor
final class CompositionRoot {
    let analyze: AnalyzeViewModel
    let history: HistoryViewModel

    init() {
        let config = PipelineConfig.default

        let supportedLanguages: [Language] = [.ru]
        let language = Language.system(supported: supportedLanguages, fallback: .ru)

        let knowledge: any KnowledgeLookup = if let bundled = try? BundledKnowledgeBase(languages: supportedLanguages) {
            bundled
        } else {
            EmptyKnowledgeLookup()
        }
        let historyRepository: any HistoryRepository = if let swiftData = try? SwiftDataHistoryRepository() {
            swiftData
        } else {
            InMemoryHistoryRepository()
        }
        let identity: any InstallIdentityProviding = UserDefaultsInstallIdentity()
        let detector: any SensitiveDetecting = CompositeSensitiveDetector(
            detectors: [RegexSensitiveDetector()] // TODO: добавить детектор имён (NLTagger)
        )
        let imaging: any ImageProcessing = FakeImageProcessing() // TODO: VisionImageProcessing(config: config)
        let service: any ExplainService = MockExplainService() // TODO: HTTPExplainService(baseURL:)

        let explainPhrase = ExplainPhraseUseCase(
            knowledge: knowledge, history: historyRepository, service: service,
            identity: identity, language: language
        )
        let analyzeScreenshot = AnalyzeScreenshotUseCase(
            imageProcessing: imaging, detector: detector,
            knowledge: knowledge, history: historyRepository, language: language, config: config
        )
        let prepareScreenshot = PrepareScreenshotUseCase(imageProcessing: imaging)
        let explainScreenshot = ExplainScreenshotUseCase(
            history: historyRepository, service: service, identity: identity, language: language
        )
        let manageHistory = ManageHistoryUseCase(history: historyRepository)

        analyze = AnalyzeViewModel(
            explainPhrase: explainPhrase,
            analyzeScreenshot: analyzeScreenshot,
            prepareScreenshot: prepareScreenshot,
            explainScreenshot: explainScreenshot
        )
        history = HistoryViewModel(manage: manageHistory)
    }
}
