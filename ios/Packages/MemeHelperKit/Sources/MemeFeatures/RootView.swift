import SwiftUI

public struct RootView: View {
    private let analyze: AnalyzeViewModel
    private let history: HistoryViewModel

    public init(analyze: AnalyzeViewModel, history: HistoryViewModel) {
        self.analyze = analyze
        self.history = history
    }

    public var body: some View {
        TabView {
            AnalyzeView(viewModel: analyze)
                .tabItem { Label(L10n.tabAnalyze, systemImage: "sparkle.magnifyingglass") }
            HistoryView(viewModel: history)
                .tabItem { Label(L10n.tabHistory, systemImage: "clock") }
        }
    }
}
