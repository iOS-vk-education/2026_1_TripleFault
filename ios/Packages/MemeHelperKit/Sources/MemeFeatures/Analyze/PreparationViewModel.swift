import Foundation
import MemeCore
import Observation

@MainActor
@Observable
public final class PreparationViewModel {
    public private(set) var session: ScreenshotSession
    public private(set) var material: PreparedMaterial?
    public private(set) var isPreparing = false
    public private(set) var errorMessage: String?

    @ObservationIgnored private let prepareUseCase: PrepareScreenshotUseCase
    @ObservationIgnored private let onSend: @MainActor (ScreenshotSession, PreparedMaterial) -> Void
    @ObservationIgnored private let onCancel: @MainActor () -> Void

    public init(
        session: ScreenshotSession,
        prepare: PrepareScreenshotUseCase,
        onSend: @escaping @MainActor (ScreenshotSession, PreparedMaterial) -> Void,
        onCancel: @escaping @MainActor () -> Void
    ) {
        self.session = session
        prepareUseCase = prepare
        self.onSend = onSend
        self.onCancel = onCancel
    }

    public func refresh() async {
        isPreparing = true
        errorMessage = nil
        do {
            material = try await prepareUseCase.execute(session: session)
        } catch {
            material = nil
            errorMessage = ErrorPresenter.message(for: error)
        }
        isPreparing = false
    }

    public func setRegion(_ id: UUID, enabled: Bool) {
        guard let index = session.regions.firstIndex(where: { $0.id == id }) else { return }
        session.regions[index].isEnabled = enabled
        Task { await refresh() }
    }

    public func setMode(_ mode: SendMode) {
        session.mode = mode
        Task { await refresh() }
    }

    /// Найденный фрагмент текста для показа в списке.
    public func fragment(for region: RedactionRegion) -> String {
        let lines = session.analysis.lines
        guard region.lineIndex < lines.count else { return "" }
        let chars = Array(lines[region.lineIndex].text)
        let start = min(region.span.start, chars.count)
        let end = max(start, min(region.span.end, chars.count))
        return String(chars[start ..< end])
    }

    public func send() {
        guard let material else { return }
        onSend(session, material)
    }

    public func cancel() {
        onCancel()
    }
}
