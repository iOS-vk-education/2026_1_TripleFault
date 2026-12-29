import CoreGraphics
import Foundation
import MemeCore
import SwiftUI

public struct PreparationView: View {
    @Bindable private var viewModel: PreparationViewModel
    @State private var showImageEditor = false
    @State private var showTextEditor = false
    @State private var text = ""
    @State private var pending: ScreenshotSession?

    public init(viewModel: PreparationViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        List {
            Section {
                Picker("Что отправить", selection: modeBinding) {
                    Text("Только текст").tag(SendMode.textOnly)
                    Text("С картинкой").tag(SendMode.imageAndText)
                }.pickerStyle(.segmented)
                if viewModel.isPreparing {
                    ProgressView("Готовим предпросмотр…")
                } else if let material = viewModel.material {
                    HStack {
                        Label("\(material.redactedCount) скрыто", systemImage: "eye.slash")
                        Spacer()
                        if let bytes = viewModel.bodyBytes {
                            Text(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file))
                                .monospacedDigit().bold().accessibilityLabel("Размер запроса \(bytes) байт")
                        }
                    }
                    if let bytes = viewModel.bodyBytes, viewModel.session.originalBytes > 0 {
                        sizeSummary(bytes: bytes, original: viewModel.session.originalBytes)
                    }
                    if material.mode == .textOnly {
                        Label("Изображение останется на телефоне", systemImage: "iphone")
                            .font(.footnote).foregroundStyle(.secondary)
                        if material.text.count < 50 {
                            Text("Текста мало. Без картинки смысл шутки может потеряться.")
                                .font(.footnote).foregroundStyle(.orange)
                        }
                    }
                }
                if let error = viewModel.errorMessage {
                    Text(error).foregroundStyle(.red)
                }
            } header: {
                Text("Что уйдёт с телефона")
            } footer: {
                Text("Данные обработает внешний ИИ-сервис. Проверьте текст и изображение перед отправкой.")
            }

            Section {
                if let jpeg = viewModel.material?.jpeg {
                    ComparisonView(original: viewModel.session.analysis.normalizedJPEG,
                                   crop: viewModel.session.crop, result: jpeg)
                        .id(viewModel.revision)
                }
                Button("Кадрировать и скрыть вручную", systemImage: "crop") { showImageEditor = true }
            } footer: {
                Text("Ручная маска скрывает в тексте всю затронутую строку.")
            }

            if let material = viewModel.material {
                Section {
                    if material.text.isEmpty {
                        Text("Текста нет").foregroundStyle(.secondary)
                    } else {
                        Text(verbatim: material.text).font(.callout)
                    }
                    Button("Править текст", systemImage: "pencil") {
                        text = material.text
                        showTextEditor = true
                    }
                    if viewModel.editedText != nil {
                        Button("Вернуть текст из OCR") { viewModel.editText(nil) }
                    }
                } header: {
                    Text("Текст запроса")
                } footer: {
                    Text("Правка текста не меняет картинку. Чтобы убрать данные из обоих мест, используйте маску.")
                }
            }

            Section("Найденные фрагменты") {
                if viewModel.session.regions.isEmpty {
                    Text("Ничего не найдено. Проверьте снимок вручную.").foregroundStyle(.secondary)
                }
                ForEach(viewModel.session.regions) { region in
                    Toggle(isOn: binding(for: region)) {
                        VStack(alignment: .leading) {
                            Text(region.kind.title)
                            Text(viewModel.fragment(for: region)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .disabled(!region.box.intersects(viewModel.session.crop))
                }
            }
        }
        .navigationTitle("Перед отправкой")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Отмена") { viewModel.cancel() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Отправить") { viewModel.send() }
                    .disabled(viewModel.bodyBytes == nil || viewModel.isPreparing)
            }
        }
        .task(id: viewModel.revision) { await viewModel.refresh() }
        .sheet(isPresented: $showImageEditor) {
            ScreenshotEditor(session: viewModel.session) { update($0) }
        }
        .sheet(isPresented: $showTextEditor) {
            NavigationStack {
                TextEditor(text: $text).padding()
                    .navigationTitle("Текст запроса")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Отмена") { showTextEditor = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Готово") {
                                viewModel.editText(text)
                                showTextEditor = false
                            }
                        }
                    }
            }
        }
        .alert("Заново собрать текст?", isPresented: Binding(
            get: { pending != nil }, set: {
                if !$0 {
                    pending = nil
                }
            }
        ), presenting: pending) { next in
            Button("Пересобрать", role: .destructive) { viewModel.update(next) }
            Button("Отмена", role: .cancel) {}
        } message: { _ in
            Text("Чтобы учесть новый кадр и маски, приложение сбросит ручные правки текста.")
        }
    }

    private func sizeSummary(bytes: Int, original: Int) -> some View {
        let saving = 1 - Double(bytes) / Double(original)
        return VStack(alignment: .leading, spacing: 6) {
            Text("Исходный файл \(original.formatted()) Б · запрос \(bytes.formatted()) Б")
                .font(.caption).foregroundStyle(.secondary)
            if saving > 0 {
                ProgressView(value: saving).tint(.green)
                Text("Экономия \(saving.formatted(.percent.precision(.fractionLength(1))))")
                    .font(.caption.bold()).foregroundStyle(.green)
            }
        }
    }

    private func update(_ next: ScreenshotSession) {
        guard next != viewModel.session else { return }
        if viewModel.editedText == nil {
            viewModel.update(next)
        } else {
            pending = next
        }
    }

    private var modeBinding: Binding<SendMode> {
        Binding(get: { viewModel.session.mode }, set: { mode in
            var next = viewModel.session
            next.mode = mode
            viewModel.update(next)
        })
    }

    private func binding(for region: RedactionRegion) -> Binding<Bool> {
        Binding(get: { region.isEnabled }, set: { enabled in
            var next = viewModel.session
            guard let i = next.regions.firstIndex(where: { $0.id == region.id }) else { return }
            next.regions[i].isEnabled = enabled
            update(next)
        })
    }
}

private struct ComparisonView: View {
    let before: CGImage?
    let after: CGImage?
    @State private var fraction = 1.0

    init(original: Data, crop: NormalizedRect, result: Data) {
        before = ScreenshotImage.decode(original, crop: crop)
        after = ScreenshotImage.decode(result)
    }

    var body: some View {
        if let after, let before {
            VStack {
                Image(decorative: after, scale: 1).resizable().scaledToFit()
                    .overlay {
                        GeometryReader { proxy in
                            let x = proxy.size.width * fraction
                            Image(decorative: before, scale: 1).resizable()
                                .frame(width: proxy.size.width, height: proxy.size.height)
                                .mask(alignment: .trailing) {
                                    Rectangle().frame(width: max(0, proxy.size.width - x))
                                }
                            if fraction > 0, fraction < 1 {
                                Rectangle().fill(.white).frame(width: 2).shadow(radius: 2).offset(x: x)
                            }
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .frame(maxWidth: .infinity, maxHeight: 345)
                HStack {
                    Text("До")
                    Slider(value: $fraction, in: 0 ... 1).accessibilityLabel("Сравнить до и после")
                    Text("После")
                }.font(.caption)
                if fraction < 1 {
                    Button("Показать итоговый снимок") { fraction = 1 }
                        .font(.footnote).buttonStyle(.borderless)
                }
            }
        }
    }
}
