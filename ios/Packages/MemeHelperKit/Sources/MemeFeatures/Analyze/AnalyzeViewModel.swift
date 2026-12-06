import Foundation
import MemeCore
import Observation

@MainActor
@Observable
public final class AnalyzeViewModel {
    public enum Route: Identifiable {
        case preparation(PreparationViewModel)
        case card(CardViewModel)

        public var id: String {
            "analyze-flow"
        }
    }

    public var phrase: String = ""
    public var route: Route?
    public private(set) var isProcessing = false
    public private(set) var errorMessage: String?

    @ObservationIgnored private let explainPhrase: ExplainPhraseUseCase
    @ObservationIgnored private let analyzeScreenshot: AnalyzeScreenshotUseCase
    @ObservationIgnored private let prepareScreenshot: PrepareScreenshotUseCase
    @ObservationIgnored private let explainScreenshot: ExplainScreenshotUseCase

    public init(
        explainPhrase: ExplainPhraseUseCase,
        analyzeScreenshot: AnalyzeScreenshotUseCase,
        prepareScreenshot: PrepareScreenshotUseCase,
        explainScreenshot: ExplainScreenshotUseCase
    ) {
        self.explainPhrase = explainPhrase
        self.analyzeScreenshot = analyzeScreenshot
        self.prepareScreenshot = prepareScreenshot
        self.explainScreenshot = explainScreenshot
    }

    public var canSubmitPhrase: Bool {
        !phrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func submitPhrase() {
        guard canSubmitPhrase else { return }
        let text = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        let useCase = explainPhrase
        route = .card(
            CardViewModel(title: text, source: { context in
                useCase.execute(phrase: text, context: context)
            })
        )
    }

    public func handlePickedImage(_ data: Data) async {
        isProcessing = true
        errorMessage = nil
        defer { isProcessing = false }
        do {
            let outcome = try await analyzeScreenshot.execute(imageData: data)
            switch outcome {
            case let .resolvedLocally(explanation):
                route = .card(CardViewModel(title: explanation.title, completed: explanation))
            case let .needsSending(session):
                let preparation = PreparationViewModel(
                    session: session,
                    prepare: prepareScreenshot,
                    onSend: { [weak self] session, material in
                        self?.startScreenshotCard(session: session, material: material)
                    },
                    onCancel: { [weak self] in
                        self?.route = nil
                    }
                )
                route = .preparation(preparation)
            }
        } catch {
            errorMessage = ErrorPresenter.message(for: error)
        }
    }

    private func startScreenshotCard(session: ScreenshotSession, material: PreparedMaterial) {
        let useCase = explainScreenshot
        route = .card(
            CardViewModel(title: L10n.analyzeScreenshotCardTitle, source: { context in
                useCase.execute(session: session, material: material, context: context)
            })
        )
    }
}
