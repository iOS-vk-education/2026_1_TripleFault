import Foundation
import MemeCore
import SwiftUI

public struct HistoryView: View {
    @Bindable private var viewModel: HistoryViewModel
    @State private var favoritesOnly = false
    @State private var search = ""

    public init(viewModel: HistoryViewModel) {
        self.viewModel = viewModel
    }

    private var items: [HistoryEntry] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return viewModel.entries.filter { item in
            (!favoritesOnly || item.isFavorite) &&
                (query.isEmpty || item.explanation.title.localizedCaseInsensitiveContains(query)
                    || item.explanation.meaning.localizedCaseInsensitiveContains(query))
        }
    }

    public var body: some View {
        NavigationStack {
            VStack {
                Picker("Показать", selection: $favoritesOnly) {
                    Text("Все").tag(false)
                    Text("Избранное").tag(true)
                }.pickerStyle(.segmented).padding(.horizontal)

                if let message = viewModel.errorMessage {
                    Text(message).foregroundStyle(.red)
                }
                if items.isEmpty {
                    if !search.isEmpty {
                        ContentUnavailableView.search(text: search)
                    } else {
                        ContentUnavailableView(
                            favoritesOnly ? "Нет избранных" : "Здесь пока пусто",
                            systemImage: favoritesOnly ? "star" : "clock",
                            description: Text(favoritesOnly ? "Нажмите на звезду в карточке." :
                                "Введите фразу или выберите скриншот на вкладке анализа.")
                        )
                    }
                } else {
                    List(items) { item in
                        Button { viewModel.open(item) } label: { row(item) }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .leading) {
                                Button(item.isFavorite ? "Убрать" : "Сохранить",
                                       systemImage: item.isFavorite ? "star.slash" : "star") {
                                    Task { await viewModel.toggleFavorite(item) }
                                }.tint(.orange)
                            }
                            .swipeActions(edge: .trailing) {
                                if favoritesOnly {
                                    Button("Убрать", systemImage: "star.slash") {
                                        Task { await viewModel.toggleFavorite(item) }
                                    }.tint(.orange)
                                } else {
                                    Button("Удалить", systemImage: "trash", role: .destructive) {
                                        Task { await viewModel.delete(item) }
                                    }
                                }
                            }
                    }.listStyle(.plain)
                }
            }
            .navigationTitle("История")
            .searchable(text: $search, prompt: "Название или смысл")
            .sheet(item: $viewModel.selected, onDismiss: {
                Task { await viewModel.reload() }
            }) { route in
                NavigationStack {
                    CardView(viewModel: route.viewModel)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Закрыть") { viewModel.selected = nil }
                            }
                        }
                }
            }
            .task { await viewModel.reload() }
        }
    }

    private func row(_ item: HistoryEntry) -> some View {
        HStack(spacing: 12) {
            if let data = item.thumbnailJPEG, let image = ScreenshotImage.decode(data) {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
                    .frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                Image(systemName: item.kind == .phrase ? "text.quote" : "photo")
                    .foregroundStyle(Color.accentColor).frame(width: 48, height: 48)
                    .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(item.explanation.title).font(.headline).lineLimit(2)
                Text(item.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if item.isDisputed {
                Image(systemName: "flag.fill").foregroundStyle(.secondary)
            }
            if item.isFavorite {
                Image(systemName: "star.fill").foregroundStyle(.orange)
            }
        }.contentShape(Rectangle())
    }
}
