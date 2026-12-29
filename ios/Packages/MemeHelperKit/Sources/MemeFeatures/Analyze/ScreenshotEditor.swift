import CoreGraphics
import Foundation
import ImageIO
import MemeCore
import SwiftUI

/// И редактор, и шторка сравнения используют одну систему координат.
enum ScreenshotImage {
    static func decode(_ data: Data, crop: NormalizedRect = .full) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        if crop == .full {
            return image
        }
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let rect = CGRect(x: crop.x * w, y: crop.y * h, width: crop.width * w, height: crop.height * h)
        return image.cropping(to: rect.integral)
    }
}

struct ScreenshotEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: ScreenshotSession
    @State private var drawing: NormalizedRect?
    @State private var cropping = false
    private let image: CGImage?
    private let apply: (ScreenshotSession) -> Void

    init(session: ScreenshotSession, apply: @escaping (ScreenshotSession) -> Void) {
        _draft = State(initialValue: session)
        image = ScreenshotImage.decode(session.analysis.normalizedJPEG)
        self.apply = apply
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Picker("Инструмент", selection: $cropping) {
                    Text("Скрыть").tag(false)
                    Text("Кадрировать").tag(true)
                }
                .pickerStyle(.segmented)
                Text(cropping ? "Выделите кадр по диагонали. Текст за рамкой не отправится." :
                    "Проведите по диагонали, чтобы скрыть область. Коснитесь маски, чтобы снять её.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable().scaledToFit()
                        .overlay {
                            GeometryReader { geometry in
                                canvas(size: geometry.size)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                if cropping {
                    HStack {
                        Button("Автокадр") { draft.crop = draft.analysis.suggestedCrop }
                            .disabled(draft.analysis.suggestedCrop == .full)
                        Button("Весь снимок") { draft.crop = .full }
                    }.buttonStyle(.bordered)
                } else {
                    Button("Отменить последнюю маску", systemImage: "arrow.uturn.backward") {
                        if !draft.manualMasks.isEmpty {
                            draft.manualMasks.removeLast()
                        }
                    }
                    .disabled(draft.manualMasks.isEmpty)
                }
            }
            .padding()
            .navigationTitle("Правка снимка")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { apply(draft); dismiss() }
                }
            }
        }
    }

    private func canvas(size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(draft.regions) { region in
                rectangle(region.box, size: size, fill: region.isEnabled ? .black : .clear,
                          stroke: region.isEnabled ? .mint : .orange)
            }
            ForEach(draft.manualMasks.indices, id: \.self) { index in
                rectangle(draft.manualMasks[index], size: size, fill: .black, stroke: .cyan)
            }
            if draft.crop != .full || cropping {
                let frame = pixels(draft.crop, in: size)
                Path { path in
                    path.addRect(CGRect(origin: .zero, size: size))
                    path.addRect(frame)
                }.fill(.black.opacity(0.6), style: FillStyle(eoFill: true))
                rectangle(draft.crop, size: size, fill: .clear, stroke: .yellow)
            }
            if let drawing {
                rectangle(drawing, size: size, fill: cropping ? .yellow.opacity(0.15) : .black,
                          stroke: cropping ? .yellow : .cyan)
            }
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { value in
                drawing = selection(value.startLocation, value.location, size)
            }
            .onEnded { value in
                drawing = nil
                let box = selection(value.startLocation, value.location, size)
                if cropping {
                    if box.width >= 0.06, box.height >= 0.06 {
                        draft.crop = box
                    }
                } else if CGFloat(box.width) * size.width >= 5, CGFloat(box.height) * size.height >= 5 {
                    draft.manualMasks.append(box)
                } else if CGFloat(box.width) * size.width < 5, CGFloat(box.height) * size.height < 5 {
                    toggle(at: value.startLocation, size: size)
                }
            })
    }

    private func toggle(at point: CGPoint, size: CGSize) {
        if let index = draft.manualMasks.lastIndex(where: { pixels($0, in: size).contains(point) }) {
            draft.manualMasks.remove(at: index)
        } else if let index = draft.regions.lastIndex(where: { pixels($0.box, in: size).contains(point) }) {
            draft.regions[index].isEnabled.toggle()
        }
    }

    private func selection(_ a: CGPoint, _ b: CGPoint, _ size: CGSize) -> NormalizedRect {
        let x1 = min(max(0, a.x / max(size.width, 1)), 1)
        let x2 = min(max(0, b.x / max(size.width, 1)), 1)
        let y1 = min(max(0, a.y / max(size.height, 1)), 1)
        let y2 = min(max(0, b.y / max(size.height, 1)), 1)
        return NormalizedRect(x: min(x1, x2), y: min(y1, y2), width: abs(x1 - x2), height: abs(y1 - y2))
    }

    private func pixels(_ box: NormalizedRect, in size: CGSize) -> CGRect {
        CGRect(x: CGFloat(box.x) * size.width, y: CGFloat(box.y) * size.height,
               width: CGFloat(box.width) * size.width, height: CGFloat(box.height) * size.height)
    }

    private func rectangle(_ box: NormalizedRect, size: CGSize, fill: Color, stroke: Color) -> some View {
        let r = pixels(box, in: size)
        return Rectangle().fill(fill).overlay { Rectangle().strokeBorder(stroke, lineWidth: 1.5) }
            .frame(width: r.width, height: r.height)
            .position(x: r.midX, y: r.midY)
    }
}
