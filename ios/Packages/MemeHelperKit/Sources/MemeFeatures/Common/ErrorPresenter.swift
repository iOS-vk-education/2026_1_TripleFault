import Foundation
import MemeCore

/// Тексты ошибок для пользователя.
enum ErrorPresenter {
    static func message(for error: Error) -> String {
        if let error = error as? ExplainError {
            switch error {
            case .invalidRequest:
                return String(
                    localized: "error.explain.invalid_request",
                    defaultValue: "Failed to build the request.",
                    bundle: .module
                )
            case .noNetwork:
                return String(
                    localized: "error.explain.no_network",
                    defaultValue: "No internet connection. Your input is saved, please try again.",
                    bundle: .module
                )
            case .timeout:
                return String(
                    localized: "error.explain.timeout",
                    defaultValue: "The server didn't respond in time.",
                    bundle: .module
                )
            case .rateLimited:
                return String(
                    localized: "error.explain.rate_limited",
                    defaultValue: "Daily request limit reached. History and local search are still available.",
                    bundle: .module
                )
            case .payloadTooLarge:
                return String(
                    localized: "error.explain.payload_too_large",
                    defaultValue: "Request is too large. Try the \"Text only\" mode.",
                    bundle: .module
                )
            case .serverBusy:
                return String(
                    localized: "error.explain.server_busy",
                    defaultValue: "The service is busy right now. Please try again later.",
                    bundle: .module
                )
            case .refused:
                return String(
                    localized: "error.explain.refused",
                    defaultValue: "AI declined to answer this request.",
                    bundle: .module
                )
            case .emptyResponse:
                return String(
                    localized: "error.explain.empty_response",
                    defaultValue: "Received an empty response. Please try again.",
                    bundle: .module
                )
            case .interrupted:
                return String(
                    localized: "error.explain.interrupted",
                    defaultValue: "Response was interrupted. Please try again.",
                    bundle: .module
                )
            }
        }
        if let error = error as? ImageProcessingError {
            switch error {
            case .unreadableImage:
                return String(
                    localized: "error.image.unreadable",
                    defaultValue: "Couldn't open the image.",
                    bundle: .module
                )
            case .processingFailed:
                return String(
                    localized: "error.image.processing_failed",
                    defaultValue: "Couldn't process the image.",
                    bundle: .module
                )
            case .notImplemented:
                return String(
                    localized: "error.image.not_implemented",
                    defaultValue: "Image processing is not connected yet.",
                    bundle: .module
                )
            }
        }
        return String(
            localized: "error.unknown",
            defaultValue: "Something went wrong. Please try again.",
            bundle: .module
        )
    }
}
