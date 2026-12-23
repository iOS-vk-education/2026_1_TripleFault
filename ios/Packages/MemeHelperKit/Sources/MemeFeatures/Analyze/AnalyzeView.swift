import MemeCore
import PhotosUI
import SwiftUI

public struct AnalyzeView: View {
    @Bindable private var viewModel: AnalyzeViewModel
    @State private var pickerItem: PhotosPickerItem?

    public init(viewModel: AnalyzeViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section(L10n.analyzeSectionTitle) {
                    TextField(L10n.analyzePhrasePlaceholder, text: $viewModel.phrase, axis: .vertical)
                        .lineLimit(1 ... 4)
                    Button(L10n.analyzeExplainButton) { viewModel.submitPhrase() }
                        .disabled(!viewModel.canSubmitPhrase)
                }
                Section {
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Label(L10n.analyzePickScreenshot, systemImage: "photo")
                    }
                    .disabled(viewModel.isProcessing)

                    if viewModel.isProcessing {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text(L10n.analyzeProcessingOnDevice)
                        }
                    }
                    if let message = viewModel.errorMessage {
                        Text(message).foregroundStyle(.red)
                    }
                } footer: {
                    Text(L10n.analyzePrivacyFooter)
                }
            }
            .navigationTitle(Text(verbatim: "Meme Helper"))
            .sheet(isPresented: Binding(
                get: { viewModel.route != nil },
                set: { if !$0 { viewModel.route = nil } }
            )) {
                if let route = viewModel.route { sheetContent(route) }
            }
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        await viewModel.handlePickedImage(data)
                    }
                    pickerItem = nil
                }
            }
        }
    }

    @ViewBuilder
    private func sheetContent(_ route: AnalyzeViewModel.Route) -> some View {
        switch route {
        case let .preparation(preparation):
            NavigationStack {
                PreparationView(viewModel: preparation)
            }
        case let .card(card):
            NavigationStack {
                CardView(viewModel: card)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(L10n.close) { viewModel.route = nil }
                        }
                    }
            }
        }
    }
}
