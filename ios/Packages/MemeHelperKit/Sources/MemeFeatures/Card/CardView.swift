import Foundation
import MemeCore
import SwiftUI

public struct CardView: View {
    @Bindable private var viewModel: CardViewModel
    @State private var copied: String?

    public init(viewModel: CardViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let data = viewModel.preview, let image = ScreenshotImage.decode(data) {
                    Image(decorative: image, scale: 1).resizable().scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .frame(maxWidth: .infinity, maxHeight: 190)
                }
                Text(viewModel.title).font(.title2.bold())
                content
                if let notice = viewModel.notice {
                    Text(notice).font(.footnote).foregroundStyle(.secondary)
                }
                if let back = viewModel.backToEditor {
                    Button("К проверке снимка", systemImage: "crop") {
                        viewModel.cancel()
                        back()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .navigationTitle("Объяснение")
        .toolbar {
            if let item = viewModel.entry {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { await viewModel.toggleFavorite() }
                    } label: {
                        Image(systemName: item.isFavorite ? "star.fill" : "star")
                            .foregroundStyle(.orange)
                            .symbolEffect(.bounce, value: item.isFavorite)
                    }
                    .accessibilityLabel(item.isFavorite ? "Убрать из избранного" : "В избранное")
                }
            }
        }
        .task { await viewModel.startIfNeeded() }
        .onDisappear { viewModel.cancel() }
        .task(id: copied) {
            guard copied != nil else { return }
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled {
                copied = nil
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch viewModel.state {
        case .loading:
            ProgressView("Анализируем…")
            Button("Отмена") { viewModel.cancel() }
        case let .streaming(draft):
            partial(draft)
            Button("Отмена") { viewModel.cancel() }
        case let .done(answer):
            result(answer)
        case .needsContext:
            Text("Не удалось уверенно объяснить").font(.headline)
            Text("Где вы это встретили и о чём шёл разговор?")
            TextField("Контекст", text: $viewModel.contextInput, axis: .vertical)
                .textFieldStyle(.roundedBorder)
            Button("Повторить с уточнением") { viewModel.retryWithContext() }
                .disabled(viewModel.contextInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || viewModel.contextInput.count > ExplainRequest.Limits.maxContextLength)
        case let .failed(error, draft):
            if let draft {
                partial(draft)
                Label("Ответ оборван", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            }
            Text(ErrorPresenter.message(for: error)).foregroundStyle(.red)
            if error != .rateLimited {
                Button("Повторить") { viewModel.retry() }
            }
        case .cancelled:
            Text("Запрос отменён").foregroundStyle(.secondary)
            Button("Повторить") { viewModel.retry() }
        }
    }

    @ViewBuilder private func partial(_ draft: ExplanationDraft) -> some View {
        section("Смысл", draft.text(for: .meaning))
        section("В чём шутка?", draft.text(for: .joke))
        section("Когда использовать", draft.text(for: .usage))
        section("Происхождение", draft.text(for: .origin))
    }

    @ViewBuilder private func result(_ answer: Explanation) -> some View {
        let local = answer.provenance != .ai
        Label(answer.provenance.title, systemImage: local ? "iphone" : "sparkles")
            .font(.subheadline.bold()).foregroundStyle(Color.accentColor)
        if local, viewModel.canRequest || viewModel.askAI != nil {
            Text("Обработано на устройстве · отправлено 0 байт").font(.footnote)
            if viewModel.askAI != nil, answer.provenance == .localKnowledge {
                Text("Распознан шаблон. Другая подпись может менять смысл.").foregroundStyle(.secondary)
            }
        }
        section("Смысл", answer.meaning)
        section("В чём шутка?", answer.joke)
        section("Когда использовать", answer.usage)
        VStack(alignment: .leading, spacing: 4) {
            Text("Происхождение").font(.headline)
            if let origin = answer.origin.text {
                Text(origin)
            }
            if let source = answer.origin.source {
                Link(source.title ?? source.url.host ?? "Источник", destination: source.url)
            } else {
                Text("Происхождение не подтверждено").foregroundStyle(.secondary)
            }
        }
        if !answer.replies.isEmpty {
            Text("Что ответить").font(.headline)
            ForEach(Array(answer.replies.enumerated()), id: \.offset) { _, reply in
                Button {
                    Clipboard.copy(reply)
                    copied = reply
                } label: {
                    HStack {
                        Text(reply).foregroundStyle(.primary).multilineTextAlignment(.leading)
                        Spacer()
                        Image(systemName: copied == reply ? "checkmark.circle.fill" : "doc.on.doc")
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .padding().background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14))
                }
                .accessibilityHint("Скопировать ответ")
            }
            if copied != nil {
                Text("Скопировано").font(.footnote).foregroundStyle(.green)
            }
        }
        Divider()
        if let item = viewModel.entry {
            if item.isDisputed {
                Label("Отмечено как неверное", systemImage: "flag.fill").foregroundStyle(.secondary)
            } else {
                Button("Неверно", systemImage: "hand.thumbsdown") {
                    Task { await viewModel.dispute() }
                }.tint(Color.secondary)
            }
        }
        if viewModel.canRequest || viewModel.askAI != nil {
            Button(local ? "Спросить у ИИ" : "Получить другой ответ") {
                viewModel.requestAnotherAnswer()
            }.buttonStyle(.bordered)
        }
    }

    @ViewBuilder private func section(_ title: String, _ text: String) -> some View {
        if !text.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.headline)
                Text(text).textSelection(.enabled)
            }
        }
    }
}
