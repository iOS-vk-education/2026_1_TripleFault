import MemeCore
import PhotosUI
import SwiftUI

public struct AnalyzeView: View {
    @Bindable private var viewModel: AnalyzeViewModel
    @State private var pickerItem: PhotosPickerItem?

    @State private var loadingPhoto = false
    @State private var photoError = false

    public init(viewModel: AnalyzeViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text("Что это значит?").font(.title2.bold())
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        HStack(spacing: 14) {
                            Image(systemName: "photo.on.rectangle.angled").font(.largeTitle)
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Выбрать скриншот").font(.headline)
                                Text("Мем или переписка").font(.subheadline)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                        }
                        .padding().frame(maxWidth: .infinity, minHeight: 98)
                        .foregroundStyle(.white)
                        .background(LinearGradient(colors: [.indigo, .blue], startPoint: .topLeading,
                                                   endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 20))
                    }
                    .disabled(loadingPhoto || viewModel.isProcessing)
                    if loadingPhoto || viewModel.isProcessing {
                        ProgressView(loadingPhoto ? "Загрузка фото…" : "Ищем текст и знакомые шаблоны…")
                    }
                    if photoError {
                        Text("Не удалось загрузить фото. Выберите его ещё раз.").foregroundStyle(.red)
                    } else if let message = viewModel.errorMessage {
                        Text(message).foregroundStyle(.red)
                    }
                    Label("Сначала проверим снимок на телефоне. Отправка в ИИ только после подтверждения.",
                          systemImage: "lock.shield")
                        .font(.footnote).foregroundStyle(.secondary)
                    Divider()
                    HStack {
                        Text("Слово или фраза").font(.headline)
                        Spacer()
                        PasteButton(payloadType: String.self) { strings in
                            if let first = strings.first {
                                viewModel.phrase = first
                            }
                        }.buttonStyle(.borderless)
                    }
                    TextField("Например, «кринж»", text: $viewModel.phrase, axis: .vertical)
                        .lineLimit(2 ... 5).padding()
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14))
                    if viewModel.phrase.count > ExplainRequest.Limits.maxTextLength {
                        Text("Сократите фразу до 4000 символов.").font(.footnote).foregroundStyle(.red)
                    }
                    Button { viewModel.submitPhrase() } label: {
                        Label("Объяснить", systemImage: "sparkles").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(!viewModel.canSubmitPhrase || loadingPhoto || viewModel.isProcessing)
                    Text("Если фразы нет в словаре и истории, её обработает внешний ИИ-сервис.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(Text(verbatim: "Meme Helper"))
            .sheet(isPresented: Binding(
                get: { viewModel.route != nil },
                set: {
                    if !$0 {
                        viewModel.route = nil
                    }
                }
            )) {
                if let route = viewModel.route {
                    sheetContent(route)
                }
            }
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                loadingPhoto = true
                photoError = false
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        loadingPhoto = false
                        await viewModel.handlePickedImage(data)
                    } else {
                        photoError = true
                    }
                    loadingPhoto = false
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
