import MemeCore
import SwiftUI

// MARK: - CardView

public struct CardView: View {
    @Bindable private var viewModel: CardViewModel

    public init(viewModel: CardViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(viewModel.title).font(.title2).bold()
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .navigationTitle(L10n.cardTitle)
        .task { viewModel.startIfNeeded() }
        .onDisappear { viewModel.cancel() }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            HStack(spacing: 8) {
                ProgressView()
                Text(L10n.cardAnalyzing)
            }
            Button(L10n.cancel) { viewModel.cancel() }
        case let .streaming(draft):
            section(L10n.cardSectionMeaning, draft.text(for: .meaning))
            section(L10n.cardSectionJoke, draft.text(for: .joke))
            section(L10n.cardSectionUsage, draft.text(for: .usage))
            originView(text: draft.text(for: .origin), source: draft.source)
            Button(L10n.cancel) { viewModel.cancel() }
        case let .done(explanation):
            Text(explanation.provenance.title)
                .font(.caption)
                .foregroundStyle(.secondary)
            if let ask = viewModel.askAI {
                if explanation.provenance == .localKnowledge {
                    Text("Объяснение шаблона. Ваша подпись может менять смысл.").font(.footnote)
                }
                Label("Без сети · отправлено 0 байт", systemImage: "iphone")
                    .font(.callout).foregroundStyle(.green)
                Button("Спросить у ИИ", action: ask).buttonStyle(.bordered)
            }
            section(L10n.cardSectionMeaning, explanation.meaning)
            section(L10n.cardSectionJoke, explanation.joke)
            section(L10n.cardSectionUsage, explanation.usage)
            originView(text: explanation.origin.text ?? "", source: explanation.origin.source)
            repliesView(explanation.replies)
        case .needsContext:
            Text(L10n.cardNeedsContextTitle).font(.headline)
            Text(L10n.cardNeedsContextDescription)
                .foregroundStyle(.secondary)
            TextField(L10n.cardNeedsContextPlaceholder, text: $viewModel.contextInput, axis: .vertical)
                .textFieldStyle(.roundedBorder)
            Button(L10n.cardRetryWithContext) { viewModel.retryWithContext() }
        case let .failed(message):
            Text(message).foregroundStyle(.red)
            Button(L10n.retry) { viewModel.retry() }
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ text: String) -> some View {
        if !text.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(text)
            }
        }
    }

    private func originView(text: String, source: SourceLink?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.cardSectionOrigin).font(.headline)
            if !text.isEmpty {
                Text(text)
            }
            if let source {
                Link(source.title ?? source.url.host ?? L10n.cardOriginSourceFallback, destination: source.url)
            } else {
                Text(L10n.cardOriginUnverified).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func repliesView(_ replies: [String]) -> some View {
        if !replies.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.cardSectionReplies).font(.headline)
                ForEach(Array(replies.enumerated()), id: \.offset) { _, reply in
                    HStack {
                        Text(reply)
                        Spacer()
                        Button(L10n.copy) { Clipboard.copy(reply) }
                            .buttonStyle(.bordered)
                    }
                }
            }
        }
    }
}
