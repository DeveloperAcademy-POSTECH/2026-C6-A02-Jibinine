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
    private let eraserCanvas = PKCanvasView()
    private var eraserState = DrawingEraserState()
    private var strokeIDs: [StrokeKey: String] = [:]
    private var previousNotes: [Annotation] = []
    private var previousColors: [ParticipantColor] = []
    private var previousEraseMode = false
    private var previousBounds = CGRect.zero
    private var toolColor: UIColor?
    private var isUsingTool = false
    private var isApplyingDrawing = false
    private var isErasing = false
    private var isApplyingEraserDrawing = false
    private var commitTask: Task<Void, Never>?

    init(model: ReadingAnnotationsViewModel, pageKey: String) {
        self.model = model
        self.pageKey = pageKey
        super.init(frame: .zero)
        backgroundColor = .clear
        clipsToBounds = true
        savedDrawing.isUserInteractionEnabled = false
        addSubview(savedDrawing)
        for drawingCanvas in [canvas, eraserCanvas] {
            drawingCanvas.delegate = self
            drawingCanvas.backgroundColor = .clear
            drawingCanvas.isOpaque = false
            drawingCanvas.overrideUserInterfaceStyle = .light
            drawingCanvas.drawingPolicy = .pencilOnly
            #if DEBUG
            if ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1" {
                drawingCanvas.drawingPolicy = .anyInput
            }
            #endif
            drawingCanvas.isScrollEnabled = false
            drawingCanvas.bounces = false
            drawingCanvas.minimumZoomScale = 1
            drawingCanvas.maximumZoomScale = 1
            drawingCanvas.contentInsetAdjustmentBehavior = .never
            drawingCanvas.isRulerActive = false
            addSubview(drawingCanvas)
        }
        canvas.accessibilityLabel = "펜 필기"
        eraserCanvas.accessibilityLabel = "내 필기 지우개"
        eraserCanvas.tool = PKEraserTool(.vector)
        render()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        let id = ObjectIdentifier(self)
        if window != nil {
            model.registerDrawingEditor(id) { [weak self] in
                self?.commitDrawing()
                self?.commitErasures()
            }
        } else {
            commitDrawing()
            commitErasures()
            model.unregisterDrawingEditor(id)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        savedDrawing.frame = bounds
        canvas.frame = bounds
        canvas.contentSize = bounds.size
        eraserCanvas.frame = bounds
        eraserCanvas.contentSize = bounds.size
        render()
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard model.usesDrawingCanvas else { return nil }
        return super.hitTest(point, with: event)
    }

    func render() {
        let enabled = model.tool == .draw
        let erasing = model.tool == .erase
        if !enabled, canvas.isDrawingEnabled { commitDrawing() }
        if !erasing, eraserCanvas.isDrawingEnabled {
            commitErasures()
            isErasing = false
        }
        canvas.isDrawingEnabled = enabled
        canvas.isUserInteractionEnabled = enabled
        canvas.isHidden = erasing
        eraserCanvas.isDrawingEnabled = erasing
        eraserCanvas.isUserInteractionEnabled = erasing
        eraserCanvas.isHidden = !erasing
        let color = model.color.annotationUIColor
        if toolColor != color {
            toolColor = color
            canvas.tool = PKInkingTool(.monoline, color: color, width: 2.5)
        }
        renderSavedDrawing()
    }

    func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
        if canvasView === eraserCanvas { isErasing = true; return }
        isUsingTool = true
        commitTask?.cancel()
    }

    func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) {
        if canvasView === eraserCanvas {
            commitErasures()
            isErasing = false
            renderSavedDrawing()
            return
        }
        isUsingTool = false
        scheduleCommit()
    }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        if canvasView === eraserCanvas { commitErasures(); return }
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

    private func commitErasures() {
        guard model.tool == .erase, !isApplyingEraserDrawing else { return }
        for id in eraserState.removedAnnotationIDs(from: eraserCanvas.drawing) { model.delete(id) }
    }

    private func renderSavedDrawing() {
        guard bounds.width > 0, bounds.height > 0, !isErasing else { return }
        let notes = model.annotations.filter { $0.pageKey == pageKey && $0.isDrawing }
        let colors = notes.map { model.displayColor(for: $0) }
        let erasing = model.tool == .erase
        guard notes != previousNotes || colors != previousColors
                || previousEraseMode != erasing || previousBounds != bounds else { return }
        previousNotes = notes
        previousColors = colors
        previousEraseMode = erasing
        previousBounds = bounds
        var strokes: [PKStroke] = []
        for (note, color) in zip(notes, colors) where !erasing || note.authorId != model.userID {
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
        isApplyingEraserDrawing = true
        if erasing {
            let ownStrokes = eraserState.load(notes, authorID: model.userID, pageKey: pageKey).map { original in
                var stroke = original
                stroke.ink = PKInk(.monoline, color: model.color.annotationUIColor)
                return stroke
            }
            eraserCanvas.drawing = PKDrawing(strokes: ownStrokes)
        } else {
            eraserState = DrawingEraserState()
            eraserCanvas.drawing = PKDrawing()
        }
        isApplyingEraserDrawing = false
    }
}

nonisolated struct DrawingEraserState {
    private struct StrokeKey: Hashable {
        let createdAt: Date
        let seed: UInt32

        init(_ stroke: PKStroke) {
            createdAt = stroke.path.creationDate
            seed = stroke.randomSeed
        }
    }

    private var keysByAnnotation: [String: Set<StrokeKey>] = [:]

    mutating func load(_ notes: [Annotation], authorID: String, pageKey: String) -> [PKStroke] {
        keysByAnnotation = [:]
        var strokes: [PKStroke] = []
        for note in notes where note.authorId == authorID && note.pageKey == pageKey && note.isDrawing {
            guard let data = note.drawingData, let drawing = try? PKDrawing(data: data),
                  !drawing.strokes.isEmpty else { continue }
            keysByAnnotation[note.id] = Set(drawing.strokes.map(StrokeKey.init))
            strokes.append(contentsOf: drawing.strokes)
        }
        return strokes
    }

    mutating func removedAnnotationIDs(from drawing: PKDrawing) -> [String] {
        let remaining = Set(drawing.strokes.map(StrokeKey.init))
        let removed = keysByAnnotation.compactMap { id, keys in
            keys.isSubset(of: remaining) ? nil : id
        }
        for id in removed { keysByAnnotation[id] = nil }
        return removed.sorted()
    }
}
