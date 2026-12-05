import Foundation

enum L10n {
    // MARK: - Tabs

    static var tabAnalyze: String {
        String(localized: "tab.analyze", defaultValue: "Analyze", bundle: .module)
    }

    static var tabHistory: String {
        String(localized: "tab.history", defaultValue: "History", bundle: .module)
    }

    // MARK: - Common

    static var close: String {
        String(localized: "common.close", defaultValue: "Close", bundle: .module)
    }

    static var cancel: String {
        String(localized: "common.cancel", defaultValue: "Cancel", bundle: .module)
    }

    static var send: String {
        String(localized: "common.send", defaultValue: "Send", bundle: .module)
    }

    static var copy: String {
        String(localized: "common.copy", defaultValue: "Copy", bundle: .module)
    }

    static var retry: String {
        String(localized: "common.retry", defaultValue: "Retry", bundle: .module)
    }

    // MARK: - Analyze

    static var analyzeSectionTitle: String {
        String(localized: "analyze.section.title", defaultValue: "What does it mean?", bundle: .module)
    }

    static var analyzePhrasePlaceholder: String {
        String(localized: "analyze.phrase.placeholder", defaultValue: "Word or phrase", bundle: .module)
    }

    static var analyzeExplainButton: String {
        String(localized: "analyze.explain_button", defaultValue: "Explain", bundle: .module)
    }

    static var analyzePickScreenshot: String {
        String(localized: "analyze.pick_screenshot", defaultValue: "Choose screenshot", bundle: .module)
    }

    static var analyzeProcessingOnDevice: String {
        String(localized: "analyze.processing_on_device", defaultValue: "Processing on device…", bundle: .module)
    }

    static var analyzePrivacyFooter: String {
        String(
            localized: "analyze.privacy_footer",
            defaultValue: "The screenshot is processed on your phone. Only what you confirm will leave your device.",
            bundle: .module
        )
    }

    static var analyzeScreenshotCardTitle: String {
        String(localized: "analyze.screenshot_card_title", defaultValue: "Screenshot", bundle: .module)
    }

    // MARK: - Preparation

    static var prepTitle: String {
        String(localized: "prep.title", defaultValue: "Review before sending", bundle: .module)
    }

    static var prepSectionPayload: String {
        String(localized: "prep.section.payload", defaultValue: "What leaves your phone", bundle: .module)
    }

    static var prepModeLabel: String {
        String(localized: "prep.mode.label", defaultValue: "Mode", bundle: .module)
    }

    static var prepModeTextOnly: String {
        String(localized: "prep.mode.text_only", defaultValue: "Text only", bundle: .module)
    }

    static var prepModeImageAndText: String {
        String(localized: "prep.mode.image_and_text", defaultValue: "Image and text", bundle: .module)
    }

    static var prepPayloadSize: String {
        String(localized: "prep.payload_size", defaultValue: "Size", bundle: .module)
    }

    static func payloadBytes(_ count: Int) -> String {
        String(localized: "prep.payload_bytes", defaultValue: "\(count) B", bundle: .module)
    }

    static var prepRedactedCount: String {
        String(localized: "prep.redacted_count", defaultValue: "Redacted fragments", bundle: .module)
    }

    static var prepSectionSensitive: String {
        String(localized: "prep.section.sensitive", defaultValue: "Sensitive fragments", bundle: .module)
    }

    static var prepNothingFound: String {
        String(localized: "prep.nothing_found", defaultValue: "Nothing found", bundle: .module)
    }

    static var prepPrivacyFooter: String {
        String(
            localized: "prep.privacy_footer",
            defaultValue: "The content will be processed by an external AI service. Make sure nothing private remains.",
            bundle: .module
        )
    }

    // MARK: - Card

    static var cardTitle: String {
        String(localized: "card.title", defaultValue: "Explanation", bundle: .module)
    }

    static var cardAnalyzing: String {
        String(localized: "card.analyzing", defaultValue: "Analyzing…", bundle: .module)
    }

    static var cardSectionMeaning: String {
        String(localized: "card.section.meaning", defaultValue: "What it means", bundle: .module)
    }

    static var cardSectionJoke: String {
        String(localized: "card.section.joke", defaultValue: "The joke", bundle: .module)
    }

    static var cardSectionUsage: String {
        String(localized: "card.section.usage", defaultValue: "How it's used", bundle: .module)
    }

    static var cardSectionOrigin: String {
        String(localized: "card.section.origin", defaultValue: "Origin", bundle: .module)
    }

    static var cardOriginSourceFallback: String {
        String(localized: "card.origin.source_fallback", defaultValue: "Source", bundle: .module)
    }

    static var cardOriginUnverified: String {
        String(localized: "card.origin.unverified", defaultValue: "Origin unverified", bundle: .module)
    }

    static var cardSectionReplies: String {
        String(localized: "card.section.replies", defaultValue: "What to reply", bundle: .module)
    }

    static var cardNeedsContextTitle: String {
        String(localized: "card.needs_context.title", defaultValue: "Couldn't explain with certainty", bundle: .module)
    }

    static var cardNeedsContextDescription: String {
        String(
            localized: "card.needs_context.description",
            defaultValue: "Add context: where you saw it and what it was about.",
            bundle: .module
        )
    }

    static var cardNeedsContextPlaceholder: String {
        String(localized: "card.needs_context.placeholder", defaultValue: "Context", bundle: .module)
    }

    static var cardRetryWithContext: String {
        String(localized: "card.retry_with_context", defaultValue: "Retry with context", bundle: .module)
    }

    static var cardCancelled: String {
        String(localized: "card.cancelled", defaultValue: "Request cancelled.", bundle: .module)
    }

    // MARK: - History

    static var historyEmptyTitle: String {
        String(localized: "history.empty.title", defaultValue: "No History Yet", bundle: .module)
    }

    static var historyEmptyDescription: String {
        String(
            localized: "history.empty.description",
            defaultValue: "Make your first request on the Analyze tab.",
            bundle: .module
        )
    }
}
