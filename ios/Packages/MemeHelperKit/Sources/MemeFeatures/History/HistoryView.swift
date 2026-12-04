import MemeCore
import SwiftUI

public struct HistoryView: View {
    @Bindable private var viewModel: HistoryViewModel

    public init(viewModel: HistoryViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        NavigationStack {
            Group {
                if viewModel.entries.isEmpty {
                    ContentUnavailableView(
                        L10n.historyEmptyTitle,
                        systemImage: "clock",
                        description: Text(L10n.historyEmptyDescription)
                    )
                } else {
                    List {
                        ForEach(viewModel.entries) { entry in
                            Button {
                                viewModel.open(entry)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.explanation.title).font(.headline)
                                    Text(entry.createdAt, style: .date)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .onDelete { offsets in
                            Task { await viewModel.delete(at: offsets) }
                        }
                    }
                }
            }
            .navigationTitle(L10n.tabHistory)
            .sheet(item: $viewModel.selected) { route in
                NavigationStack {
                    CardView(viewModel: route.viewModel)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button(L10n.close) { viewModel.selected = nil }
                            }
                        }
                }
            }
            .task { await viewModel.reload() }
        }
    }
}
