import ImageIO
import MemeCore
import SwiftUI

public struct PreparationView: View {
    @Bindable private var viewModel: PreparationViewModel

    public init(viewModel: PreparationViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        List {
            if viewModel.session.mode == .imageAndText {
                Section("Предпросмотр отправляемого изображения") {
                    if let jpeg = viewModel.material?.jpeg,
                       let image = previewImage(from: jpeg)
                    {
                        image
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 320, maxHeight: 500)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    } else if viewModel.isPreparing {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    } else if viewModel.errorMessage != nil {
                        Text("Не удалось подготовить изображение.")
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Предпросмотр недоступен.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Section(L10n.prepSectionPayload) {
                Picker(L10n.prepModeLabel, selection: modeBinding) {
                    Text(L10n.prepModeTextOnly).tag(SendMode.textOnly)
                    Text(L10n.prepModeImageAndText).tag(SendMode.imageAndText)
                }
                if let material = viewModel.material {
                    LabeledContent(L10n.prepPayloadSize, value: L10n.payloadBytes(material.payloadBytes))
                    LabeledContent(L10n.prepRedactedCount, value: material.redactedCount.formatted())
                } else if viewModel.isPreparing {
                    ProgressView()
                }
                if let message = viewModel.errorMessage {
                    Text(message).foregroundStyle(.red)
                }
            }
            Section(L10n.prepSectionSensitive) {
                if viewModel.session.regions.isEmpty {
                    Text(L10n.prepNothingFound).foregroundStyle(.secondary)
                }
                ForEach(viewModel.session.regions) { region in
                    Toggle(isOn: regionBinding(region.id)) {
                        VStack(alignment: .leading) {
                            Text(region.kind.title)
                            Text(viewModel.fragment(for: region))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section {
                EmptyView()
            } footer: {
                Text(L10n.prepPrivacyFooter)
            }
        }
        .navigationTitle(L10n.prepTitle)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(L10n.cancel) { viewModel.cancel() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(L10n.send) { viewModel.send() }
                    .disabled(viewModel.material == nil || viewModel.isPreparing)
            }
        }
        .task { await viewModel.refresh() }
    }

    private func previewImage(from data: Data) -> Image? {
        guard
            let source = CGImageSourceCreateWithData(data as CFData, nil),
            let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else {
            return nil
        }

        return Image(decorative: cgImage, scale: 1, orientation: .up)
    }

    private var modeBinding: Binding<SendMode> {
        Binding(
            get: { viewModel.session.mode },
            set: { viewModel.setMode($0) }
        )
    }

    private func regionBinding(_ id: UUID) -> Binding<Bool> {
        Binding(
            get: { viewModel.session.regions.first(where: { $0.id == id })?.isEnabled ?? false },
            set: { viewModel.setRegion(id, enabled: $0) }
        )
    }
}
