import PencilKit
import UIKit

@MainActor
final class DrawingAnnotationView: UIView, PKCanvasViewDelegate {
    private struct StrokeKey: Hashable {
        let createdAt: Date
        let seed: UInt32
    }

    private let model: ReadingAnnotationsViewModel
    private let pageKey: String
    private let savedDrawing = UIImageView()
    private let canvas = PKCanvasView()
    private var strokeIDs: [StrokeKey: String] = [:]
    private var previousNotes: [Annotation] = []
    private var previousColors: [ParticipantColor] = []
    private var toolColor: UIColor?
    private var isUsingTool = false
    private var isApplyingDrawing = false
    private var commitTask: Task<Void, Never>?

    init(model: ReadingAnnotationsViewModel, pageKey: String) {
        self.model = model
        self.pageKey = pageKey
        super.init(frame: .zero)
        backgroundColor = .clear
        clipsToBounds = true
        savedDrawing.isUserInteractionEnabled = false
        addSubview(savedDrawing)
        canvas.delegate = self
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.overrideUserInterfaceStyle = .light
        canvas.drawingPolicy = .pencilOnly
        canvas.isScrollEnabled = false
        canvas.bounces = false
        canvas.minimumZoomScale = 1
        canvas.maximumZoomScale = 1
        canvas.contentInsetAdjustmentBehavior = .never
        canvas.isRulerActive = false
        canvas.accessibilityLabel = "펜 필기"
        addSubview(canvas)
        render()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        let id = ObjectIdentifier(self)
        if window != nil {
            model.registerDrawingEditor(id) { [weak self] in self?.commitDrawing() }
        } else {
            commitDrawing()
            model.unregisterDrawingEditor(id)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        savedDrawing.frame = bounds
        canvas.frame = bounds
        canvas.contentSize = bounds.size
        render()
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard model.tool == .draw else { return nil }
        return super.hitTest(point, with: event)
    }

    func render() {
        let enabled = model.tool == .draw
        if !enabled, canvas.isDrawingEnabled { commitDrawing() }
        canvas.isDrawingEnabled = enabled
        canvas.isUserInteractionEnabled = enabled
        let color = model.color.annotationUIColor
        if toolColor != color {
            toolColor = color
            canvas.tool = PKInkingTool(.monoline, color: color, width: 2.5)
        }
        renderSavedDrawing()
    }

    func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
        isUsingTool = true
        commitTask?.cancel()
    }

    func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) {
        isUsingTool = false
        scheduleCommit()
    }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        guard !isApplyingDrawing, !isUsingTool else { return }
        scheduleCommit()
    }

    private func scheduleCommit() {
        commitTask?.cancel()
        commitTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
            guard let self, !self.isUsingTool else { return }
            self.commitDrawing()
        }
    }

    private func commitDrawing() {
        guard !isApplyingDrawing else { return }
        let strokes = canvas.drawing.strokes
        guard !strokes.isEmpty else { return }
        var remaining: [PKStroke] = []
        for stroke in strokes {
            let key = StrokeKey(createdAt: stroke.path.creationDate, seed: stroke.randomSeed)
            let id = strokeIDs[key] ?? UUID().uuidString
            strokeIDs[key] = id
            let data = PKDrawing(strokes: [stroke]).dataRepresentation()
            if !model.saveStroke(id: id, pageKey: pageKey, data: data) { remaining.append(stroke) }
        }
        guard remaining.count != strokes.count else { return }
        renderSavedDrawing()
        isApplyingDrawing = true
        canvas.drawing = PKDrawing(strokes: remaining)
        isApplyingDrawing = false
    }

    private func renderSavedDrawing() {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let notes = model.annotations.filter { $0.pageKey == pageKey && $0.isDrawing }
        let colors = notes.map { model.displayColor(for: $0) }
        guard notes != previousNotes || colors != previousColors else { return }
        previousNotes = notes
        previousColors = colors
        var strokes: [PKStroke] = []
        for (note, color) in zip(notes, colors) {
            guard let data = note.drawingData, let drawing = try? PKDrawing(data: data) else { continue }
            strokes += drawing.strokes.map { original in
                var stroke = original
                stroke.ink = PKInk(.monoline, color: color.annotationUIColor)
                return stroke
            }
        }
        savedDrawing.image = strokes.isEmpty ? nil : PKDrawing(strokes: strokes).image(
            from: bounds, scale: max(traitCollection.displayScale, 1)
        )
    }
}
