import PencilKit
import UIKit

/// 한 페이지의 펜 입력과 지우개 입력을 담당한다. 저장 요청은 ViewModel에 전달한다.
@MainActor
final class DrawingAnnotationView: UIView, PKCanvasViewDelegate {
    private var voiceOver: VoiceOverLocalization {
        VoiceOverLocalization(isVoiceOverEnabled: UIAccessibility.isVoiceOverRunning)
    }
    private struct StrokeKey: Hashable {
        let createdAt: Date
        let seed: UInt32
    }

    private let model: ReadingAnnotationsViewModel
    private let pageKey: String
    // 저장된 획은 이미지로 표시하고, 새로 그리는 획만 별도의 입력 캔버스에 받는다.
    private let savedDrawing = UIImageView()
    /// 작성자 이름표가 가리키는 참여자의 획만 따로 진하게 그린다 (나머지 필기는 연하게)
    private let highlightedDrawing = UIImageView()
    private var highlightedAnnotationID: String?
    private let canvas = AnnotationCanvasView()
    // 지우개에는 내 획만 넣는다. 다른 사람의 획은 이미지에 남아 지워지지 않는다.
    private let eraserCanvas = AnnotationCanvasView()
    let annotationContentView: UIView = AnnotationContentView()
    var acceptsFingerDrawing: Bool { canvas.drawingPolicy == .anyInput }
    /// 저장된 획 전체의 투명도. 다른 참여자의 메모 작성자를 보여 주는 동안 다른 메모를 연하게 할 때 쓴다.
    var savedDrawingAlpha: CGFloat {
        get { savedDrawing.alpha }
        set { savedDrawing.alpha = newValue }
    }
    private var eraserState = DrawingEraserState()
    private var strokeIDs: [StrokeKey: String] = [:]
    private var previousNotes: [Annotation] = []
    private var previousColors: [ParticipantColor] = []
    private var previousEraseMode = false
    private var previousBounds = CGRect.zero
    private var toolColor: UIColor?
    private var toolWidth: CGFloat?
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
        highlightedDrawing.isUserInteractionEnabled = false
        highlightedDrawing.isHidden = true
        addSubview(highlightedDrawing)
        for drawingCanvas in [canvas, eraserCanvas] {
            drawingCanvas.annotationContentView = annotationContentView
            drawingCanvas.delegate = self
            drawingCanvas.backgroundColor = .clear
            drawingCanvas.isOpaque = false
            drawingCanvas.overrideUserInterfaceStyle = .light
            drawingCanvas.drawingPolicy = AppLayout.isPhone ? .anyInput : .pencilOnly
            // 프리뷰에는 실제 Pencil이 없으므로 마우스 입력도 허용한다.
            if ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1" {
                drawingCanvas.drawingPolicy = .anyInput
            }
            drawingCanvas.isScrollEnabled = false
            drawingCanvas.bounces = false
            drawingCanvas.minimumZoomScale = 1
            drawingCanvas.maximumZoomScale = 1
            drawingCanvas.contentInsetAdjustmentBehavior = .never
            drawingCanvas.isRulerActive = false
            addSubview(drawingCanvas)
            // PencilKit은 필기 제스처를 내부 입력 뷰에 붙인다. 메모는 그 뷰의 형제라서
            // 메모 위에서 시작한 획도 받도록 공개 제스처를 공통 부모인 캔버스에 연결한다.
            // 제스처의 delegate·입력 정책과 메모의 손가락 편집 제스처는 그대로 둔다.
            let drawingGesture = drawingCanvas.drawingGestureRecognizer
            if drawingGesture.view !== drawingCanvas {
                drawingCanvas.addGestureRecognizer(drawingGesture)
            }
        }
        eraserCanvas.tool = PKEraserTool(.vector)
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: DrawingAnnotationView, _: UITraitCollection) in
            self.previousBounds = .zero
            self.render()
        }
        render()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // 페이지 이동·도구 변경 때 아직 캔버스에 남아 있는 획도 저장하도록 콜백을 등록한다.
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
        annotationContentView.frame = bounds
        render()
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard model.usesDrawingCanvas else {
            return annotationContentView.hitTest(convert(point, to: annotationContentView), with: event)
        }
        return super.hitTest(point, with: event)
    }

    /// 도구 선택·참여자 색·펜 굵기를 캔버스에 반영한다.
    func render() {
        canvas.accessibilityLabel = voiceOver("reading.annotation.drawing", "펜 필기")
        eraserCanvas.accessibilityLabel = voiceOver("reading.annotation.eraser", "내 필기 지우개")
        let enabled = model.tool == .draw
        let erasing = model.tool == .erase
        if !enabled, canvas.isDrawingEnabled { commitDrawing() }
        if !erasing, eraserCanvas.isDrawingEnabled {
            commitErasures()
            isErasing = false
        }
        canvas.isDrawingEnabled = enabled
        canvas.isUserInteractionEnabled = enabled
        // 입력 캔버스는 펜 사용 중에만 표시한다. 다른 도구에서는 아래의 저장된 필기 이미지를 보여 준다.
        canvas.isHidden = !enabled
        eraserCanvas.isDrawingEnabled = erasing
        eraserCanvas.isUserInteractionEnabled = erasing
        eraserCanvas.isHidden = !erasing
        // 필기 제스처가 붙은 캔버스의 자손으로 기록을 두어 기록 위에서 시작한 Pencil도 받는다.
        // 손가락은 기록의 기존 제어기로 전달하며, 도구가 바뀔 때만 컨테이너를 옮긴다.
        let contentHost: UIView = model.usesDrawingCanvas ? (erasing ? eraserCanvas : canvas) : self
        if annotationContentView.superview !== contentHost {
            // 필기 표시보다 뒤에 두어 사진 위에 그린 획도 보이도록 한다.
            contentHost.insertSubview(annotationContentView, at: 0)
            contentHost.insertSubview(savedDrawing, aboveSubview: annotationContentView)
            contentHost.insertSubview(highlightedDrawing, aboveSubview: savedDrawing)
        }
        annotationContentView.frame = bounds
        let color = model.color.annotationUIColor.resolvedColor(with: traitCollection)
        let width = CGFloat(model.penWidth)
        // 진행 중인 획은 유지하고, 펜을 뗀 뒤 최신 색·굵기를 다음 획에 적용한다.
        if !isUsingTool && (toolColor != color || toolWidth != width) {
            canvas.tool = PKInkingTool(.monoline, color: color, width: width)
            toolColor = color
            toolWidth = width
        }
        renderSavedDrawing()
    }

    func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
        if canvasView === eraserCanvas {
            model.beginEraseHistory()
            isErasing = true
            return
        }
        isUsingTool = true
        commitTask?.cancel()
    }

    func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) {
        if canvasView === eraserCanvas {
            commitErasures()
            model.endEraseHistory()
            isErasing = false
            renderSavedDrawing()
            return
        }
        isUsingTool = false
        scheduleCommit()
        render()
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

    /// 완성된 획을 하나씩 저장한다. 페이지 전체를 덮어쓰지 않아 다른 사람의 필기와 섞이지 않는다.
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

    /// 지우개로 없어진 획을 찾아 해당 메모의 삭제를 요청한다. 획 전체가 지워지는 방식이다.
    private func commitErasures() {
        guard model.tool == .erase, !isApplyingEraserDrawing else { return }
        for id in eraserState.removedAnnotationIDs(from: eraserCanvas.drawing) { model.delete(id) }
    }

    /// 누른 위치 가까이에 있는 다른 참여자의 필기 메모 ID. 겹치면 가장 위(나중에 그린) 획을 고른다.
    /// - 획은 쪽 좌표(고정 크기 페이지)로 저장되어 있어, 누른 위치도 같은 좌표로 비교한다
    func otherDrawingNoteID(at point: CGPoint) -> String? {
        let notes = model.annotations.filter {
            $0.pageKey == pageKey && $0.isDrawing && $0.authorId != model.userID
        }
        let threshold = DrawingHitTest.distance
        for note in notes.reversed() {
            guard let data = note.drawingData, let drawing = try? PKDrawing(data: data) else { continue }
            for stroke in drawing.strokes.reversed()
            where stroke.renderBounds.insetBy(dx: -threshold, dy: -threshold).contains(point) {
                let isNear = stroke.path.interpolatedPoints(by: .distance(DrawingHitTest.sampleSpacing)).contains { sample in
                    let location = sample.location.applying(stroke.transform)
                    return hypot(location.x - point.x, location.y - point.y) <= threshold + sample.size.width / 2
                }
                if isNear { return note.id }
            }
        }
        return nil
    }

    /// 작성자 이름표가 가리키는 필기 메모의 작성자 획을 이 쪽에서 모두 모아 진하게 그린다.
    /// - nil이면 강조를 해제한다. 강조한 뷰를 돌려줘서, 이름표를 띄울 때 커졌다 돌아오는 효과를 줄 수 있다
    @discardableResult
    func highlightDrawing(of annotationID: String?) -> UIView? {
        guard let annotationID,
              let target = model.annotations.first(where: { $0.id == annotationID && $0.isDrawing }) else {
            highlightedAnnotationID = nil
            highlightedDrawing.isHidden = true
            highlightedDrawing.image = nil
            return nil
        }
        guard highlightedAnnotationID != annotationID else { return highlightedDrawing }
        highlightedAnnotationID = annotationID
        var strokes: [PKStroke] = []
        for note in model.annotations where note.pageKey == pageKey && note.isDrawing && note.authorId == target.authorId {
            guard let data = note.drawingData, let drawing = try? PKDrawing(data: data) else { continue }
            let color = model.displayColor(for: note).annotationUIColor
            strokes += drawing.strokes.map { original in
                var stroke = original
                stroke.ink = PKInk(.monoline, color: color)
                return stroke
            }
        }
        let highlighted = PKDrawing(strokes: strokes)
        let rect = highlighted.bounds.insetBy(dx: -DrawingHitTest.highlightPadding, dy: -DrawingHitTest.highlightPadding)
        guard !strokes.isEmpty, rect.width > 0, rect.height > 0 else {
            highlightedDrawing.isHidden = true
            return nil
        }
        // 획이 있는 영역만 이미지로 만들어, 커졌다 돌아오는 효과가 필기 묶음의 가운데를 기준으로 동작하게 한다
        highlightedDrawing.image = highlighted.image(from: rect, scale: max(traitCollection.displayScale, 1))
        highlightedDrawing.frame = rect
        highlightedDrawing.isHidden = false
        return highlightedDrawing
    }

    private enum DrawingHitTest {
        /// 획에서 이 거리(쪽 좌표) 안을 누르면 그 획을 누른 것으로 본다
        static let distance: CGFloat = 14
        static let sampleSpacing: CGFloat = 4
        static let highlightPadding: CGFloat = 8
    }

    /// 메모·색상·크기가 바뀌었을 때만 저장된 필기 이미지를 다시 만든다.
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
                stroke.ink = PKInk(.monoline, color: color.annotationUIColor.resolvedColor(with: traitCollection))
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
                stroke.ink = PKInk(.monoline, color: model.color.annotationUIColor.resolvedColor(with: traitCollection))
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

/// 기록이 필기 표시 뒤에 있어도 터치는 기록부터 찾는다.
/// Pencil 필기 recognizer는 이 캔버스의 자손에서 시작한 터치도 관찰한다.
@MainActor
private final class AnnotationCanvasView: PKCanvasView {
    weak var annotationContentView: UIView?

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden, alpha > 0.01, isUserInteractionEnabled, bounds.contains(point) else { return nil }
        if let content = annotationContentView, content.superview === self,
           let hit = content.hitTest(convert(point, to: content), with: event) { return hit }
        return super.hitTest(point, with: event)
    }
}

/// 빈 영역은 캔버스로 통과시키고, 기록과 바깥으로 나온 편집 핸들만 터치를 받는다.
@MainActor
private final class AnnotationContentView: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden, alpha > 0.01, isUserInteractionEnabled, bounds.contains(point) else { return nil }
        for view in subviews.reversed() {
            if let hit = view.hitTest(convert(point, to: view), with: event) { return hit }
        }
        return nil
    }
}

/// 저장된 메모 ID와 PencilKit 획을 연결해, 지우개 사용 전후에 사라진 메모 ID를 찾는다.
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
