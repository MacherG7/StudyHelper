import StudyCore
import StudyData
import SwiftUI

/// "Position anpassen": the page image (zoomable) with the frame of one highlight; corner and edge handles resize
/// it, dragging inside moves it. "Speichern" stores the frame as a correction (`StudyRepository.setHighlightRect`),
/// the words are reassigned (at least half of a word inside the frame).
struct HighlightRectEditor: View {
    let source: Source
    let highlight: RecognizedHighlight

    @Environment(\.dismiss) private var dismiss
    @Environment(\.studyRepository) private var repository
    @State private var rect: NormalizedRect
    @State private var image: UIImage?
    @State private var errorMessage: String?
    @State private var lines: [RecognizedLine] = []

    init(source: Source, highlight: RecognizedHighlight) {
        self.source = source
        self.highlight = highlight
        _rect = State(initialValue: highlight.rect)
    }

    /// Text of the words the frame currently covers (what the highlight will contain).
    private var coveredText: String {
        HighlightCorrectionMerger.words(in: rect, lines: lines).text
    }

    var body: some View {
        let covered = coveredText
        NavigationStack {
            VStack(spacing: 0) {
                Group {
                    if let image {
                        RectEditingCanvas(image: image, rect: $rect, color: highlight.displayColor)
                    } else if source.imageData == nil {
                        ContentUnavailableView(
                            "Kein Bild", systemImage: "photo", description: Text("Das Bild dieser Seite ist nicht gespeichert."))
                    } else {
                        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                VStack(alignment: .leading, spacing: 4) {
                    Text(covered.isEmpty ? "Der Rahmen erfasst kein Wort." : "Erfasste Wörter: \(covered)")
                        .font(.callout)
                        .foregroundStyle(covered.isEmpty ? .orange : .primary)
                        .accessibilityIdentifier("highlightRectWords")
                    Text("Ziehe an den Ecken und Kanten, um den Rahmen zu ändern, oder in der Mitte, um ihn zu verschieben. Ein Wort gehört dazu, wenn mindestens die Hälfte im Rahmen liegt.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(.bar)
            }
            .navigationTitle("Position anpassen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                        .accessibilityIdentifier("cancelHighlightRectButton")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern", action: save)
                        .disabled(covered.isEmpty)
                        .accessibilityIdentifier("saveHighlightRectButton")
                }
            }
            .errorAlert($errorMessage)
        }
        .accessibilityIdentifier("highlightRectEditor")
        .task(id: source.id) {
            lines = source.currentDigitization?.lines ?? []
            if let data = source.imageData {
                image = await UIImage(data: data)?.byPreparingForDisplay()
            }
        }
    }

    private func save() {
        do {
            try repository?.setHighlightRect(rect, id: highlight.id, in: source)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// The zoomable page with the editable frame.
private struct RectEditingCanvas: View {
    let image: UIImage
    @Binding var rect: NormalizedRect
    let color: Color

    @State private var zoom: CGFloat = 1
    @State private var baseZoom: CGFloat = 1
    @State private var position = ScrollPosition()

    private static let maxZoom: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            let fit = fitSize(in: geo.size)
            let content = CGSize(width: fit.width * zoom, height: fit.height * zoom)
            ScrollView([.horizontal, .vertical]) {
                ZStack(alignment: .topLeading) {
                    Image(uiImage: image)
                        .resizable()
                        .frame(width: content.width, height: content.height)
                        .accessibilityLabel("Originalbild der Seite")
                    EditableFrame(rect: $rect, size: content, color: color)
                }
                .frame(width: content.width, height: content.height, alignment: .topLeading)
                .frame(minWidth: geo.size.width, minHeight: geo.size.height)
            }
            .scrollPosition($position)
            .background(Color(.secondarySystemBackground))
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { value in zoom = min(max(baseZoom * value.magnification, 1), Self.maxZoom) }
                    .onEnded { _ in baseZoom = zoom }
            )
            .overlay(alignment: .bottomTrailing) { zoomControls(viewport: geo.size) }
            .task(id: geo.size.width) { focus(viewport: geo.size) }
        }
    }

    private func fitSize(in viewport: CGSize) -> CGSize {
        guard image.size.width > 0, image.size.height > 0, viewport.width > 0, viewport.height > 0 else { return .zero }
        let scale = min(viewport.width / image.size.width, viewport.height / image.size.height)
        return CGSize(width: image.size.width * scale, height: image.size.height * scale)
    }

    /// Zooms so that the frame fills about half of the width (at most 4×) and centers it.
    private func focus(viewport: CGSize) {
        let fit = fitSize(in: viewport)
        guard fit.width > 0 else { return }
        let wanted = min(max(viewport.width * 0.5 / max(rect.width * fit.width, 1), 1), 4)
        zoom = wanted
        baseZoom = wanted
        let content = CGSize(width: fit.width * wanted, height: fit.height * wanted)
        Task {
            try? await Task.sleep(for: .milliseconds(120))
            let x = min(max(rect.midX * content.width - viewport.width / 2, 0), max(content.width - viewport.width, 0))
            let y = min(max(rect.midY * content.height - viewport.height / 2, 0), max(content.height - viewport.height, 0))
            position.scrollTo(x: x, y: y)
        }
    }

    private func zoomControls(viewport: CGSize) -> some View {
        HStack(spacing: 0) {
            Button("Verkleinern", systemImage: "minus") { setZoom(zoom / 1.5) }
                .disabled(zoom <= 1.01)
            Divider().frame(height: 22)
            Button("Zum Rahmen", systemImage: "scope") { focus(viewport: viewport) }
            Divider().frame(height: 22)
            Button("Vergrößern", systemImage: "plus") { setZoom(zoom * 1.5) }
                .disabled(zoom >= Self.maxZoom - 0.01)
        }
        .labelStyle(.iconOnly)
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(.regularMaterial, in: Capsule())
        .padding(10)
    }

    private func setZoom(_ value: CGFloat) {
        withAnimation {
            zoom = min(max(value, 1), Self.maxZoom)
            baseZoom = zoom
        }
    }
}

/// Which part of the frame a drag changes.
private enum FrameHandle: String, CaseIterable {
    case topLeading, top, topTrailing, trailing, bottomTrailing, bottom, bottomLeading, leading

    var movesLeft: Bool { [.topLeading, .leading, .bottomLeading].contains(self) }
    var movesRight: Bool { [.topTrailing, .trailing, .bottomTrailing].contains(self) }
    var movesTop: Bool { [.topLeading, .top, .topTrailing].contains(self) }
    var movesBottom: Bool { [.bottomLeading, .bottom, .bottomTrailing].contains(self) }

    /// Position on the frame as a fraction of its size.
    var anchor: CGPoint {
        CGPoint(x: movesLeft ? 0 : (movesRight ? 1 : 0.5), y: movesTop ? 0 : (movesBottom ? 1 : 0.5))
    }
}

/// The highlight's frame with drag handles; also adjustable with VoiceOver actions.
private struct EditableFrame: View {
    @Binding var rect: NormalizedRect
    let size: CGSize
    let color: Color

    /// The frame when the current drag began.
    @State private var start: NormalizedRect?

    private static let minimumSize = 0.005
    private static let handleSize: CGFloat = 22
    /// Step of the VoiceOver actions (page fraction).
    private static let step = 0.01

    var body: some View {
        let frame = CGRect(
            x: rect.x * size.width, y: rect.y * size.height,
            width: rect.width * size.width, height: rect.height * size.height)
        ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(color.opacity(0.18))
                .overlay(Rectangle().strokeBorder(Color.accentColor, lineWidth: 2))
                .frame(width: max(frame.width, 1), height: max(frame.height, 1))
                .contentShape(Rectangle())
                .offset(x: frame.minX, y: frame.minY)
                .gesture(drag(nil))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Rahmen der Hervorhebung")
                .accessibilityValue(spokenRect)
                .accessibilityAction(named: "Nach links") { nudge(dx: -Self.step) }
                .accessibilityAction(named: "Nach rechts") { nudge(dx: Self.step) }
                .accessibilityAction(named: "Nach oben") { nudge(dy: -Self.step) }
                .accessibilityAction(named: "Nach unten") { nudge(dy: Self.step) }
                .accessibilityAction(named: "Breiter") { resize(dw: Self.step) }
                .accessibilityAction(named: "Schmaler") { resize(dw: -Self.step) }
                .accessibilityAction(named: "Höher") { resize(dh: Self.step) }
                .accessibilityAction(named: "Niedriger") { resize(dh: -Self.step) }
                .accessibilityIdentifier("highlightRectFrame")
            ForEach(FrameHandle.allCases, id: \.self) { handle in
                Circle()
                    .fill(Color.white)
                    .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: 2))
                    .frame(width: Self.handleSize, height: Self.handleSize)
                    .padding(8)
                    .contentShape(Rectangle())
                    .offset(
                        x: frame.minX + frame.width * handle.anchor.x - Self.handleSize / 2 - 8,
                        y: frame.minY + frame.height * handle.anchor.y - Self.handleSize / 2 - 8)
                    .gesture(drag(handle))
                    .accessibilityHidden(true)
                    .accessibilityIdentifier("highlightRectHandle-\(handle.rawValue)")
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private var spokenRect: String {
        let percent = { (value: Double) in "\(Int((value * 100).rounded())) Prozent" }
        return "links \(percent(rect.x)), oben \(percent(rect.y)), Breite \(percent(rect.width)), Höhe \(percent(rect.height))"
    }

    /// Drag of a handle (resize) or of the frame itself (`nil`, move).
    private func drag(_ handle: FrameHandle?) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let base = start ?? rect
                if start == nil { start = rect }
                guard size.width > 0, size.height > 0 else { return }
                let dx = value.translation.width / size.width
                let dy = value.translation.height / size.height
                rect = handle.map { Self.resized(base, handle: $0, dx: dx, dy: dy) } ?? Self.moved(base, dx: dx, dy: dy)
            }
            .onEnded { _ in start = nil }
    }

    static func moved(_ r: NormalizedRect, dx: Double, dy: Double) -> NormalizedRect {
        NormalizedRect(
            x: min(max(r.x + dx, 0), max(1 - r.width, 0)), y: min(max(r.y + dy, 0), max(1 - r.height, 0)),
            width: r.width, height: r.height)
    }

    static func resized(_ r: NormalizedRect, handle: FrameHandle, dx: Double, dy: Double) -> NormalizedRect {
        var left = r.minX, right = r.maxX, top = r.minY, bottom = r.maxY
        if handle.movesLeft { left = min(max(left + dx, 0), right - minimumSize) }
        if handle.movesRight { right = max(min(right + dx, 1), left + minimumSize) }
        if handle.movesTop { top = min(max(top + dy, 0), bottom - minimumSize) }
        if handle.movesBottom { bottom = max(min(bottom + dy, 1), top + minimumSize) }
        return NormalizedRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    private func nudge(dx: Double = 0, dy: Double = 0) {
        rect = Self.moved(rect, dx: dx, dy: dy)
    }

    private func resize(dw: Double = 0, dh: Double = 0) {
        rect = Self.resized(rect, handle: .bottomTrailing, dx: dw, dy: dh)
    }
}
