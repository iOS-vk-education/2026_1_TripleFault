import Foundation
import MemeCore
import Observation

@MainActor @Observable
public final class PreparationViewModel {
    public private(set) var session: ScreenshotSession
    public private(set) var material: PreparedMaterial?
    public private(set) var bodyBytes: Int?
    public private(set) var errorMessage: String?
    public private(set) var isPreparing = true
    public private(set) var editedText: String?
    public private(set) var revision = 0

    private let prepare: PrepareScreenshotUseCase
    private let explain: ExplainScreenshotUseCase
    private let onSend: @MainActor (ScreenshotSession, PreparedMaterial) -> Void
    private let onCancel: @MainActor () -> Void

    public init(session: ScreenshotSession, prepare: PrepareScreenshotUseCase,
                explain: ExplainScreenshotUseCase,
                onSend: @escaping @MainActor (ScreenshotSession, PreparedMaterial) -> Void,
                onCancel: @escaping @MainActor () -> Void)
    {
        self.session = session
        self.prepare = prepare
        self.explain = explain
        self.onSend = onSend
        self.onCancel = onCancel
    }

    public func update(_ next: ScreenshotSession) {
        guard next != session else { return }
        if next.crop != session.crop || next.manualMasks != session.manualMasks || next.regions != session.regions {
            editedText = nil
        }
        session = next
        invalidate()
    }

    public func editText(_ text: String?) {
        editedText = text
        invalidate()
    }

    private func invalidate() {
        material = nil
        bodyBytes = nil
        errorMessage = nil
        isPreparing = true
        revision += 1
    }

    /// SwiftUI отменяет предыдущую задачу при смене revision.
    public func refresh() async {
        guard isPreparing else { return }
        let current = revision
        do {
            let prepared = try await prepare.execute(session: session)
            guard !Task.isCancelled, current == revision else { return }
            let final = PreparedMaterial(
                mode: prepared.mode, text: editedText ?? prepared.text,
                jpeg: prepared.jpeg, redactedCount: prepared.redactedCount
            )
            material = final
            let clean = final.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if final.mode == .textOnly, clean.isEmpty {
                errorMessage = "Добавьте текст или выберите отправку с картинкой."
            } else if final.text.count > ExplainRequest.Limits.maxTextLength {
                errorMessage = "Сократите текст до \(ExplainRequest.Limits.maxTextLength) символов."
            } else {
                bodyBytes = try explain.bodySize(for: final)
            }
        } catch {
            guard !Task.isCancelled, current == revision else { return }
            errorMessage = ErrorPresenter.message(for: error)
        }
        isPreparing = false
    }

    public func fragment(for region: RedactionRegion) -> String {
        let text = session.analysis.lines[region.lineIndex].text
        return String(text.dropFirst(region.span.start).prefix(region.span.length))
    }

    public func send() {
        guard !isPreparing, bodyBytes != nil, let material else { return }
        onSend(session, material)
    }

    public func cancel() {
        onCancel()
    }
}
