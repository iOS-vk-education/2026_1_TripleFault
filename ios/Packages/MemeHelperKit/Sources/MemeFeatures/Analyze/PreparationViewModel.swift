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
    @ObservationIgnored private var refreshID = UUID()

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
        let id = UUID()
        refreshID = id
        
        await performRefresh(id: id)
    }
    
    private func performRefresh(id: UUID) async {
        isPreparing = true
        material = nil
        errorMessage = nil
        
        do {
            let prepared = try await prepareUseCase.execute(session: session)
            guard refreshID == id else { return }
            
            material = prepared
        } catch {
            guard refreshID == id else { return }
            
            material = nil
            errorMessage = ErrorPresenter.message(for: error)
        }
        
        guard refreshID == id else { return }
        
        isPreparing = false
    }

    public func setRegion(_ id: UUID, enabled: Bool) {
        guard let index = session.regions.firstIndex(where: { $0.id == id }) else { return }
        session.regions[index].isEnabled = enabled
        invalidateAndRefresh()
    }

    public func setMode(_ mode: SendMode) {
        session.mode = mode
        invalidateAndRefresh()
    }
    
    private func invalidateAndRefresh() {
        let id = UUID()
        refreshID = id
        
        material = nil
        isPreparing = true
        errorMessage = nil
        
        Task {
            await performRefresh(id: id)
        }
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
        guard !isPreparing, let material else { return }
        onSend(session, material)
    }

    public func cancel() {
        onCancel()
    }
}
