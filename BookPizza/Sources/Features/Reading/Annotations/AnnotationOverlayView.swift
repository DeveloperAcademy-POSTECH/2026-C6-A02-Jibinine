import Combine
import SwiftUI
import UIKit

/// EPUB 본문 위에 얹는 투명한 메모 레이어. 본문 HTML은 수정하지 않는다.
/// 텍스트·사진·음성 상자와 펜 캔버스를 같은 페이지 좌표 안에 배치한다.
@MainActor
final class AnnotationOverlayView: UIView, UIGestureRecognizerDelegate {
    private let model: ReadingAnnotationsViewModel
    private let pageKey: String
    private let drawingView: DrawingAnnotationView
    private var boxes: [String: AnnotationTextBox] = [:]
    private var mediaBoxes: [String: MediaAnnotationBox] = [:]
    private var createdDiscussionBoxes: [String: ReadingCreatedDiscussionMarkerView] = [:]
    /// 다른 참여자의 메모를 눌렀을 때 이 쪽 상단에 띄우는 작성자 이름표
    private var authorChip: UIHostingController<AnnotationAuthorChip>?
    /// 강조 효과를 한 번만 주기 위해, 마지막으로 보여 준 이름표를 기억한다
    private var shownAuthorTagID: UUID?
    private var observation: AnyCancellable?
    private var voiceOverObservation: AnyCancellable?
    /// 문단별 목록으로 확인하는 메모만 기존 레이어의 탐색에서 제외해 중복 낭독을 막는다.
    var usesGroupedVoiceOverMemos = false {
        didSet { if usesGroupedVoiceOverMemos != oldValue { render() } }
    }
    // 본문을 담은 부모의 배율. 위치 표시 자체는 이 배율을 상쇄해 일정한 크기로 보여 준다.
    var displayScale: CGFloat = 1 {
        didSet { if displayScale != oldValue { render() } }
    }

    init(model: ReadingAnnotationsViewModel, pageKey: String) {
        self.model = model
        self.pageKey = pageKey
        drawingView = DrawingAnnotationView(model: model, pageKey: pageKey)
        super.init(frame: .zero)
        backgroundColor = .clear
        clipsToBounds = true
        addSubview(drawingView)
        let tap = UITapGestureRecognizer(target: self, action: #selector(tappedBackground(_:)))
        tap.delegate = self
        addGestureRecognizer(tap)
        observation = model.objectWillChange.sink { [weak self] in
            // @Published의 willChange 시점 이후 값으로 렌더링한다.
            DispatchQueue.main.async { [weak self] in self?.render() }
        }
        voiceOverObservation = NotificationCenter.default.publisher(for: UIAccessibility.voiceOverStatusDidChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.render() }
        render()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        drawingView.frame = bounds
        render()
    }

    // 터치를 메모가 받을지, 아래의 책 넘김 화면으로 통과시킬지 결정한다.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard model.areAnnotationsVisible, !isHidden, alpha > 0, bounds.contains(point) else { return nil }
        if model.tool == .discussion {
            for view in drawingView.annotationContentView.subviews.reversed() {
                if let box = view as? ReadingCreatedDiscussionMarkerView,
                   let hit = box.hitTest(convert(point, to: box), with: event) { return hit }
            }
            // 대화 위치를 추가할 때는 기존 텍스트·사진 위에도 위치를 찍을 수 있다.
            return self
        }
        if let hit = super.hitTest(point, with: event), hit !== self { return hit }
        // 읽기 모드의 빈 영역에서는 네이티브 책장 넘기기 제스처를 방해하지 않는다.
        // 작성자 이름표가 떠 있으면 빈 곳을 눌러 닫을 수 있게 탭을 받는다.
        // 읽기 모드에서 다른 참여자의 필기를 누르면 작성자를 보여 줄 수 있게 탭을 받는다.
        if model.tool != .read || model.selectedID != nil || model.authorTag != nil { return self }
        return drawingView.otherDrawingNoteID(at: point) != nil ? self : nil
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if model.usesDrawingCanvas {
            // 캔버스 빈 영역의 손가락 탭만 선택 해제에 사용한다. Pencil 필기는 가로채지 않는다.
            return !drawingView.acceptsFingerDrawing && touch.type == .direct
                && touch.view?.isDescendant(of: drawingView) == true
                && touch.view?.isDescendant(of: drawingView.annotationContentView) != true
        }
        return touch.view === self
    }

    @objc private func tappedBackground(_ gesture: UITapGestureRecognizer) {
        // 필기는 펜·지우개가 아닌 읽기 모드에서만 작성자를 보여 준다 (다른 도구에서는 탭이 메모를 놓는 위치라서)
        if model.tool == .read, model.selectedID == nil,
           let id = drawingView.otherDrawingNoteID(at: gesture.location(in: self)) {
            model.showAuthor(of: id)
        } else if model.authorTag != nil {
            // 이름표가 떠 있을 때 빈 곳을 누르면 이름표만 닫는다 (메모를 새로 추가하지 않음)
            model.dismissAuthorTag()
        } else if model.selectedID != nil {
            model.finishEditing()
        } else if bounds.width > 0, bounds.height > 0 {
            let point = gesture.location(in: self)
            model.tapPage(pageKey: pageKey, x: point.x / bounds.width, y: point.y / bounds.height)
        }
    }

    /// 현재 페이지의 메모만 표시한다. 저장된 0~1 비율 좌표를 페이지 안의 실제 좌표로 바꾼다.
    private func render() {
        isHidden = !model.areAnnotationsVisible
        drawingView.render()
        guard model.areAnnotationsVisible else { return }
        let values = model.annotations.filter { $0.pageKey == pageKey && $0.isText }
        let ids = Set(values.map(\.id))
        for id in Array(boxes.keys) where !ids.contains(id) {
            boxes.removeValue(forKey: id)?.removeFromSuperview()
        }
        for value in values {
            let box: AnnotationTextBox
            if let existing = boxes[value.id] { box = existing }
            else {
                box = AnnotationTextBox(model: model, id: value.id)
                boxes[value.id] = box
                drawingView.annotationContentView.addSubview(box)
            }
            box.frame = CGRect(x: value.x * bounds.width, y: value.y * bounds.height,
                               width: value.width * bounds.width, height: value.height * bounds.height)
            box.configure(value, selected: model.selectedID == value.id)
            box.accessibilityElementsHidden =  usesGroupedVoiceOverMemos
            box.isUserInteractionEnabled = !model.usesDrawingCanvas || !drawingView.acceptsFingerDrawing
        }
        let attachments = model.annotations.filter { $0.pageKey == pageKey && $0.attachment != nil }
        let mediaIDs = Set(attachments.map(\.id))
        for id in Array(mediaBoxes.keys) where !mediaIDs.contains(id) {
            mediaBoxes.removeValue(forKey: id)?.removeFromSuperview()
        }
        for value in attachments {
            let box: MediaAnnotationBox
            if let existing = mediaBoxes[value.id] { box = existing }
            else {
                box = MediaAnnotationBox(model: model, id: value.id)
                mediaBoxes[value.id] = box
                drawingView.annotationContentView.addSubview(box)
            }
            if !box.isResizing {
                box.frame = CGRect(x: value.x * bounds.width, y: value.y * bounds.height,
                                   width: value.width * bounds.width, height: value.height * bounds.height)
            }
            box.configure(value, selected: model.selectedID == value.id)
            box.accessibilityElementsHidden = usesGroupedVoiceOverMemos && value.attachment?.kind == .audio
            box.isUserInteractionEnabled = !model.usesDrawingCanvas || !drawingView.acceptsFingerDrawing
        }
        bringSubviewToFront(drawingView)
        if let selectedID = model.selectedID {
            if let box = mediaBoxes[selectedID] { drawingView.annotationContentView.bringSubviewToFront(box) }
            else if let box = boxes[selectedID] { drawingView.annotationContentView.bringSubviewToFront(box) }
        }
        renderCreatedDiscussions()
        renderAuthorTag()
    }

    /// 작성자 이름표가 이 쪽의 메모를 가리키면, 쪽 상단 가운데에 이름표를 띄우고 그 메모를 강조한다.
    /// - 누른 메모는 맨 앞으로 올리고, 같은 쪽의 다른 메모는 연하게 해서 겹친 메모도 읽을 수 있게 한다
    private func renderAuthorTag() {
        let tag = model.authorTag.flatMap { $0.pageKey == pageKey ? $0 : nil }
        let highlightedDrawing = drawingView.highlightDrawing(of: tag?.annotationID)
        let target: UIView? = tag.flatMap { boxes[$0.annotationID] ?? mediaBoxes[$0.annotationID] } ?? highlightedDrawing
        applyAuthorTagDimming(target: tag == nil ? nil : target, isActive: tag != nil)

        guard let tag else {
            hideAuthorChip()
            shownAuthorTagID = nil
            return
        }
        if let target, target.superview === drawingView.annotationContentView {
            drawingView.annotationContentView.bringSubviewToFront(target)
        }
        let chip = authorChip ?? makeAuthorChip(tag)
        chip.rootView = AnnotationAuthorChip(tag: tag)
        layoutAuthorChip(chip.view)
        bringSubviewToFront(chip.view)

        guard shownAuthorTagID != tag.id else { return }
        shownAuthorTagID = tag.id
        UIView.animate(withDuration: AuthorTagLayout.fadeDuration) { chip.view.alpha = 1 }
        if let target { bounce(target) }
    }

    /// 누른 메모 외의 메모·필기를 연하게 한다. 값이 바뀔 때만 애니메이션을 준다.
    private func applyAuthorTagDimming(target: UIView?, isActive: Bool) {
        let others: [UIView] = Array(boxes.values) + Array(mediaBoxes.values) + Array(createdDiscussionBoxes.values)
        let otherAlpha: CGFloat = isActive ? AuthorTagLayout.dimmedAlpha : 1
        let needsChange = drawingView.savedDrawingAlpha != otherAlpha
            || others.contains { $0.alpha != ($0 === target ? 1 : otherAlpha) }
        guard needsChange else { return }
        UIView.animate(withDuration: AuthorTagLayout.fadeDuration) {
            for view in others { view.alpha = view === target ? 1 : otherAlpha }
            self.drawingView.savedDrawingAlpha = otherAlpha
        }
    }

    private func makeAuthorChip(_ tag: AnnotationAuthorTag) -> UIHostingController<AnnotationAuthorChip> {
        let chip = UIHostingController(rootView: AnnotationAuthorChip(tag: tag))
        chip.view.backgroundColor = .clear
        chip.view.isUserInteractionEnabled = false
        chip.view.alpha = 0
        addSubview(chip.view)
        authorChip = chip
        return chip
    }

    /// 쪽 상단 가운데에 둔다. 쪽이 표시 배율로 줄거나 커져도 이름표는 화면 기준 같은 크기로 보이게 배율을 상쇄한다.
    /// - 큰 글씨에서도 쪽 너비(화면 기준)를 넘지 않도록 너비를 제한한다
    private func layoutAuthorChip(_ chipView: UIView) {
        let scale = max(displayScale, 0.01)
        let maxWidth = max(bounds.width * scale - AuthorTagLayout.horizontalInset * 2, 0)
        let fitting = chipView.sizeThatFits(CGSize(width: maxWidth, height: .greatestFiniteMagnitude))
        let size = CGSize(width: min(fitting.width, maxWidth), height: fitting.height)
        chipView.transform = .identity
        chipView.bounds = CGRect(origin: .zero, size: size)
        chipView.transform = CGAffineTransform(scaleX: 1 / scale, y: 1 / scale)
        chipView.center = CGPoint(
            x: bounds.midX,
            y: (AuthorTagLayout.topInset + size.height / 2) / scale
        )
    }

    private func hideAuthorChip() {
        guard let chipView = authorChip?.view, chipView.alpha > 0 else { return }
        UIView.animate(withDuration: AuthorTagLayout.fadeDuration) { chipView.alpha = 0 }
    }

    /// 누른 메모가 살짝 커졌다 돌아온다. 동작 줄이기가 켜져 있으면 생략한다 (다른 메모를 연하게 하는 것만 유지).
    private func bounce(_ view: UIView) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let animation = CAKeyframeAnimation(keyPath: "transform.scale")
        animation.values = [1, AuthorTagLayout.bounceScale, 1]
        animation.keyTimes = [0, 0.4, 1]
        animation.duration = AuthorTagLayout.bounceDuration
        animation.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeInEaseOut)]
        view.layer.add(animation, forKey: "authorTagBounce")
    }

    private enum AuthorTagLayout {
        /// 쪽 위쪽 끝에서 이름표까지의 화면 기준 거리
        static let topInset: CGFloat = 8
        /// 이름표가 쪽 좌우 끝에 붙지 않도록 남기는 화면 기준 여백
        static let horizontalInset: CGFloat = 16
        static let dimmedAlpha: CGFloat = 0.25
        static let fadeDuration: TimeInterval = 0.2
        static let bounceScale: CGFloat = 1.08
        static let bounceDuration: CFTimeInterval = 0.3
    }

    private func renderCreatedDiscussions() {
        let discussions = model.discussions?.visibleDiscussions.filter { $0.pageKey == pageKey } ?? []
        let ids = Set(discussions.map(\.id))
        for id in Array(createdDiscussionBoxes.keys) where !ids.contains(id) {
            createdDiscussionBoxes.removeValue(forKey: id)?.removeFromSuperview()
        }
        for discussion in discussions {
            guard let member = model.discussions?.members[discussion.authorId] else { continue }
            let box: ReadingCreatedDiscussionMarkerView
            if let existing = createdDiscussionBoxes[discussion.id] { box = existing }
            else {
                box = ReadingCreatedDiscussionMarkerView(
                    onSelect: { [weak model] in model?.selectDiscussion(discussion.id) },
                    onMoveBegan: { [weak model, pageKey] in
                        model?.beginMovingDiscussion(discussion.id, pageKey: pageKey) == true
                    },
                    onMove: { [weak model, pageKey] point in
                        model?.moveDiscussion(discussion.id, pageKey: pageKey, x: point.x, y: point.y)
                    }
                )
                createdDiscussionBoxes[discussion.id] = box
                drawingView.annotationContentView.addSubview(box)
            }
            box.configure(selected: model.discussions?.selectedID == discussion.id,
                          color: member.participant.color.annotationUIColor,
                          canMove: model.discussions?.canMove(discussion.id, pageKey: pageKey) == true,
                          allowsPencilInteraction: !model.usesDrawingCanvas)
            box.accessibilityElementsHidden = usesGroupedVoiceOverMemos
            if !box.isMoving {
                box.place(at: CGPoint(x: discussion.x, y: discussion.y), pageSize: bounds.size, displayScale: displayScale)
            }
            box.isUserInteractionEnabled = !model.usesDrawingCanvas || !drawingView.acceptsFingerDrawing
            drawingView.annotationContentView.bringSubviewToFront(box)
        }
    }
}

/// 텍스트 메모 하나의 입력·이동·크기 조절을 담당한다.
/// 한글 조합과 키보드 포커스를 직접 제어하기 위해 UITextView를 사용한다.
@MainActor
private final class AnnotationTextBox: UIView, UITextViewDelegate, UIGestureRecognizerDelegate, UIScribbleInteractionDelegate {
    private var voiceOver: VoiceOverLocalization {
        VoiceOverLocalization(isVoiceOverEnabled: UIAccessibility.isVoiceOverRunning)
    }
    private let model: ReadingAnnotationsViewModel
    private let id: String
    private let editor = UITextView()
    private let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
    private let placeholder = UILabel()
    private let deleteButton = UIButton(type: .system)
    private let leftResizeHandle = TextWidthResizeHandle(frame: .zero)
    private let rightResizeHandle = TextWidthResizeHandle(frame: .zero)
    private var selected = false
    private var value: Annotation?
    private var initialFrame = CGRect.zero
    private var focusRevision = 0
    private var suppressContentFitting = false
    private weak var inputVisibilityHandler: (any ReadingTextInputVisibilityHandling)?
    private lazy var moveGesture = UIPanGestureRecognizer(target: self, action: #selector(dragNote(_:)))

    init(model: ReadingAnnotationsViewModel, id: String) {
        self.model = model
        self.id = id
        super.init(frame: .zero)
        layer.cornerRadius = 20
        backgroundColor = .clear
        editor.backgroundColor = .clear
        editor.textContainerInset = UIEdgeInsets(top: 2, left: 2, bottom: 4, right: 2)
        editor.textContainer.lineFragmentPadding = 0
        editor.delegate = self
        editor.addInteraction(UIScribbleInteraction(delegate: self))
        editor.accessibilityLabel = voiceOver("reading.annotation.text", "페이지 텍스트 메모")
        addSubview(editor)

        blurView.isUserInteractionEnabled = false
        blurView.alpha = 0.9
        blurView.clipsToBounds = true
        blurView.isHidden = true
        insertSubview(blurView, at: 0)

        placeholder.text = "텍스트 입력"
        placeholder.isUserInteractionEnabled = false
        placeholder.isAccessibilityElement = false
        editor.addSubview(placeholder)

        moveGesture.maximumNumberOfTouches = 1
        moveGesture.delegate = self
        addGestureRecognizer(moveGesture)
        // 입력창 스크롤보다 박스 전체 이동을 우선해 글자 위에서도 드래그할 수 있다.
        editor.panGestureRecognizer.require(toFail: moveGesture)
        editor.accessibilityHint = voiceOver("reading.annotation.text.hint", "탭하여 입력하고, 드래그하여 메모를 이동할 수 있어요.")
        deleteButton.setImage(Self.icon(named: "x"), for: .normal)
        deleteButton.accessibilityLabel = voiceOver("reading.annotation.delete", "내 메모 삭제")
        deleteButton.addTarget(self, action: #selector(removeNote), for: .touchUpInside)
        addSubview(deleteButton)
        deleteButton.layer.cornerRadius = 12
        deleteButton.layer.borderWidth = 1
        for handle in [leftResizeHandle, rightResizeHandle] {
            let resizePan = UIPanGestureRecognizer(target: self, action: #selector(resizeWidth(_:)))
            resizePan.maximumNumberOfTouches = 1
            resizePan.delegate = self
            handle.addGestureRecognizer(resizePan)
            addSubview(handle)
        }
        leftResizeHandle.onAdjust = { [weak self] increase in self?.adjustWidth(.left, increase: increase) }
        rightResizeHandle.onAdjust = { [weak self] increase in self?.adjustWidth(.right, increase: increase) }
        let tap = UITapGestureRecognizer(target: self, action: #selector(selectNote))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        tap.require(toFail: moveGesture)
        addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static func icon(named name: String) -> UIImage? {
        guard let image = UIImage(named: name) else { return nil }
        return UIGraphicsImageRenderer(size: CGSize(width: 18, height: 18)).image { _ in
            image.draw(in: CGRect(x: 0, y: 0, width: 18, height: 18))
        }.withRenderingMode(.alwaysTemplate)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil, selected { requestEditorFocus() }
        else if window == nil {
            focusRevision += 1
            endInputVisibility()
        }
    }

    /// 내 메모를 선택한 경우에만 입력과 편집 핸들을 켠다. 다른 사람의 메모는 읽기만 가능하다.
    func configure(_ value: Annotation, selected: Bool) {
        let newlySelected = selected && !self.selected
        self.value = value
        self.selected = selected
        let own = value.authorId == model.userID
        let color = model.displayColor(for: value).annotationUIColor
        isUserInteractionEnabled = true
        let editable = own && selected
        if editor.isEditable != editable { editor.isEditable = editable }
        if editor.isSelectable != editable { editor.isSelectable = editable }
        if editor.isUserInteractionEnabled != editable { editor.isUserInteractionEnabled = editable }
        if editor.textColor != color { editor.textColor = color }
        editor.tintColor = color
        let font = UIFont(name: "GriunMyoeunHeullim-Regular", size: value.fontSize)
            ?? UIFont.systemFont(ofSize: value.fontSize)
        let fontChanged = editor.font != font
        if fontChanged { editor.font = font }
        // 커서 이동/한글 조합 중 서버 snapshot이 와도 editor를 덮어쓰지 않는다.
        if !editor.isFirstResponder, editor.text != value.text { editor.text = value.text }
        placeholder.font = font
        placeholder.textColor = color.withAlphaComponent(0.3)
        placeholder.isHidden = !selected || !editor.text.isEmpty
        deleteButton.backgroundColor = color
        deleteButton.tintColor = UIColor(Color.iconOnAccent)
        deleteButton.layer.borderColor = color.cgColor
        deleteButton.isHidden = !selected
        for handle in [leftResizeHandle, rightResizeHandle] {
            handle.backgroundColor = color
            handle.isHidden = !editable
        }
        layer.borderWidth = selected ? 1 : 0
        layer.borderColor = color.cgColor
        blurView.isHidden = !selected
        editor.accessibilityLabel = voiceOver("reading.annotation.text", "페이지 텍스트 메모")
        editor.accessibilityHint = voiceOver("reading.annotation.text.hint", "탭하여 입력하고, 드래그하여 메모를 이동할 수 있어요.")
        deleteButton.accessibilityLabel = voiceOver("reading.annotation.delete", "내 메모 삭제")
        leftResizeHandle.accessibilityLabel = voiceOver("reading.annotation.resize.left", "텍스트 왼쪽 너비 조절")
        rightResizeHandle.accessibilityLabel = voiceOver("reading.annotation.resize.right", "텍스트 오른쪽 너비 조절")
        for handle in [leftResizeHandle, rightResizeHandle] {
            handle.accessibilityHint = voiceOver("reading.annotation.resize.widthHint", "위로 쓸면 너비가 넓어지고, 아래로 쓸면 좁아집니다.")
        }
        // 다른 참여자의 메모는 색으로만 작성자가 구분되므로, 작성자 이름을 함께 읽어 준다
        editor.accessibilityValue = own
            ? voiceOver("reading.annotation.own", "내 메모")
            : model.authorName(of: value).memoAccessibilityValue(using: voiceOver)
        if selected {
            model.registerEditor(id: id) { [weak self] in self?.commitAndResign() }
        } else if editor.isFirstResponder {
            commitAndResign()
        }
        if editable, newlySelected || fontChanged { fitHeightToContent(persist: false) }
        if newlySelected { requestEditorFocus() }
        else if !selected {
            focusRevision += 1
            cancelInputPreparation()
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        blurView.frame = bounds
        blurView.layer.cornerRadius = layer.cornerRadius
        blurView.layer.cornerCurve = layer.cornerCurve
        editor.frame = CGRect(x: 12, y: 12, width: max(bounds.width - 24, 0), height: max(bounds.height - 24, 0))
        placeholder.frame = CGRect(x: 2, y: 2, width: max(editor.bounds.width - 4, 0), height: editor.font?.lineHeight ?? 24)

        let canvas = superview?.bounds ?? frame.insetBy(dx: -12, dy: -12)
        deleteButton.frame = CGRect(x: max(-12, canvas.minX - frame.minX),
                                    y: max(-12, canvas.minY - frame.minY), width: 24, height: 24)
        let handleSize = TextWidthResizeHandle.visibleSize
        leftResizeHandle.frame = CGRect(x: max(-handleSize.width / 2, canvas.minX - frame.minX),
                                        y: (bounds.height - handleSize.height) / 2,
                                        width: handleSize.width, height: handleSize.height)
        rightResizeHandle.frame = CGRect(x: min(bounds.width - handleSize.width / 2,
                                               canvas.maxX - frame.minX - handleSize.width),
                                         y: (bounds.height - handleSize.height) / 2,
                                         width: handleSize.width, height: handleSize.height)
        let widthValue = "\(Int((bounds.width / max(canvas.width, 1) * 100).rounded()))%"
        leftResizeHandle.accessibilityValue = widthValue
        rightResizeHandle.accessibilityValue = widthValue
        reportInputVisibility()
    }

    // 삭제 버튼을 먼저 확인하고, 좌우 핸들은 표시 크기보다 넓은 영역에서 조작할 수 있게 한다.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden, alpha > 0.01, isUserInteractionEnabled else { return nil }
        if !deleteButton.isHidden,
           let hit = deleteButton.hitTest(convert(point, to: deleteButton), with: event) { return hit }
        for handle in [leftResizeHandle, rightResizeHandle] where !handle.isHidden {
            if handle.touchFrame.contains(point) { return handle }
        }
        return super.hitTest(point, with: event)
    }

    func scribbleInteraction(_ interaction: UIScribbleInteraction, shouldBeginAt location: CGPoint) -> Bool {
        // 펜·지우개에서는 메모 위의 Pencil을 손글씨 텍스트 변환에 사용하지 않는다.
        !model.usesDrawingCanvas
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard !model.usesDrawingCanvas || touch.type == .direct else { return false }
        if gestureRecognizer.view === leftResizeHandle || gestureRecognizer.view === rightResizeHandle {
            return selected && value?.authorId == model.userID
        }
        if gestureRecognizer === moveGesture {
            guard selected, value?.authorId == model.userID else { return false }
            // 삭제와 크기 조절은 각각의 기존 동작으로 처리한다.
            return touch.view !== deleteButton && touch.view?.isDescendant(of: deleteButton) != true
                && touch.view !== leftResizeHandle && touch.view !== rightResizeHandle
        }
        guard selected else { return true }
        return touch.view === editor || touch.view?.isDescendant(of: editor) == true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer is UIPanGestureRecognizer || otherGestureRecognizer is UIPanGestureRecognizer { return false }
        return true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        ReadingAnnotationGesturePriority.prefersEditing(gestureRecognizer, over: otherGestureRecognizer)
    }

    @objc private func selectNote() {
        if value?.authorId == model.userID {
            // model.select가 이전 메모의 입력을 끝내기 전에 다음 포커스를 예약한다.
            inputVisibilityReceiver()?.prepareTextInput(editor)
            if model.selectedID != id { model.select(id) }
            if selected { requestEditorFocus() }
        }
        else { model.showAuthor(of: id) }
    }
    @objc private func removeNote() { model.delete(id) }

    func textViewDidBeginEditing(_ textView: UITextView) {
        reportInputVisibility()
    }

    func textViewDidChangeSelection(_ textView: UITextView) {
        reportInputVisibility()
    }

    func textViewDidChange(_ textView: UITextView) {
        placeholder.isHidden = !selected || !textView.text.isEmpty
        // 조합 중인 글자도 높이 계산에는 반영하되, 저장은 기존처럼 조합 확정 후에 한다.
        fitHeightToContent(persist: false)
        reportInputVisibility()
        // 'ㅎ → 하 → 한'처럼 조합 중인 글자는 덮어쓰지 않고, 조합이 확정된 뒤 반영한다.
        guard textView.markedTextRange == nil else { return }
        let limited = String(textView.text.prefix(2000))
        if textView.text != limited {
            textView.text = limited
            fitHeightToContent(persist: false)
        }
        model.updateText(id: id, text: limited)
    }

    func textViewDidEndEditing(_ textView: UITextView) {
        endInputVisibility()
        placeholder.isHidden = !selected || !textView.text.isEmpty
        model.updateText(id: id, text: textView.text)
        if !suppressContentFitting { fitHeightToContent() }
    }

    private func reportInputVisibility() {
        guard editor.isFirstResponder, window != nil else { return }
        inputVisibilityReceiver()?.revealTextInput(editor)
    }

    private func inputVisibilityReceiver() -> (any ReadingTextInputVisibilityHandling)? {
        guard window != nil else { return nil }
        if inputVisibilityHandler == nil {
            // 메모 모델에 화면 좌표를 저장하지 않고, 이 입력창을 담은 가장 가까운 리더로 전달한다.
            var responder: UIResponder? = next
            while let current = responder {
                if let handler = current as? any ReadingTextInputVisibilityHandling {
                    inputVisibilityHandler = handler
                    break
                }
                responder = current.next
            }
        }
        return inputVisibilityHandler
    }

    private func cancelInputPreparation() {
        inputVisibilityHandler?.cancelTextInputPreparation(editor)
    }

    private func endInputVisibility() {
        // 뷰가 분리된 뒤에도 종료를 전달할 수 있도록 입력 시작 때 찾은 수신자를 기억한다.
        cancelInputPreparation()
        inputVisibilityHandler?.endTextInput(editor)
        inputVisibilityHandler = nil
    }

    /// 마지막 한글 조합까지 확정하고, 실제 입력창의 포커스와 키보드를 내려놓는다.
    private func commitAndResign(fitContent: Bool = true) {
        focusRevision += 1
        cancelInputPreparation()
        editor.unmarkText()
        model.updateText(id: id, text: editor.text)
        suppressContentFitting = true
        editor.resignFirstResponder()
        suppressContentFitting = false
        if fitContent { fitHeightToContent() }
    }

    /// 사용자가 고른 너비는 유지하고, 줄바꿈된 내용에 맞춰 높이만 갱신한다.
    private func fitHeightToContent(persist: Bool = true) {
        guard selected, value?.authorId == model.userID,
              let canvas = superview, canvas.bounds.width > 0, canvas.bounds.height > 0 else { return }
        let rect = frameFittingText(frame, in: canvas.bounds)
        guard abs(rect.height - bounds.height) > 0.5 || abs(rect.minY - frame.minY) > 0.5 else { return }
        applyFrame(rect, in: canvas, persist: persist)
    }

    private func frameFittingText(_ rect: CGRect, in canvas: CGRect) -> CGRect {
        let size = editor.sizeThatFits(CGSize(width: max(rect.width - 24, 1), height: .greatestFiniteMagnitude))
        return ReadingTextBoxLayout.fittingHeight(rect, contentHeight: ceil(size.height) + 24, in: canvas)
    }

    private func applyFrame(_ rect: CGRect, in canvas: UIView, persist: Bool) {
        frame = rect
        setNeedsLayout()
        layoutIfNeeded()
        model.updateFrame(id: id, x: rect.minX / canvas.bounds.width, y: rect.minY / canvas.bounds.height,
                          width: rect.width / canvas.bounds.width, height: rect.height / canvas.bounds.height,
                          persist: persist)
    }

    /// 새 상자가 화면에 붙은 뒤 포커스를 준다. 이후 선택이 바뀌면 이전 요청은 무시한다.
    private func requestEditorFocus() {
        focusRevision += 1
        inputVisibilityReceiver()?.prepareTextInput(editor)
        focusEditor(revision: focusRevision, attempts: 3)
    }

    private func focusEditor(revision: Int, attempts: Int) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.focusRevision == revision else { return }
            guard self.selected, self.model.selectedID == self.id,
                  self.model.areAnnotationsVisible, self.window != nil else {
                self.cancelInputPreparation()
                return
            }
            self.layoutIfNeeded()
            if self.editor.isFirstResponder {
                self.reportInputVisibility()
                return
            }
            if self.editor.becomeFirstResponder() {
                self.reportInputVisibility()
            } else if attempts > 1 {
                DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(100)) { [weak self] in
                    self?.focusEditor(revision: revision, attempts: attempts - 1)
                }
            } else {
                self.cancelInputPreparation()
            }
        }
    }

    @objc private func dragNote(_ gesture: UIPanGestureRecognizer) {
        guard selected, value?.authorId == model.userID,
              let canvas = superview, !canvas.bounds.isEmpty else { return }
        if gesture.state == .began {
            commitAndResign(fitContent: false)
            initialFrame = frame
        }
        let delta = gesture.translation(in: canvas)
        let rect = initialFrame.offsetBy(dx: delta.x, dy: delta.y)
        let ended = [.ended, .cancelled, .failed].contains(gesture.state)
        model.updateFrame(id: id, x: rect.minX / canvas.bounds.width, y: rect.minY / canvas.bounds.height,
                          width: rect.width / canvas.bounds.width, height: rect.height / canvas.bounds.height,
                          persist: ended)
    }

    @objc private func resizeWidth(_ gesture: UIPanGestureRecognizer) {
        guard selected, value?.authorId == model.userID,
              let canvas = superview, !canvas.bounds.isEmpty else { return }
        if gesture.state == .began {
            // 키보드를 닫을 때 너비가 바뀌지 않도록 자동 높이 조절은 이후에 적용한다.
            commitAndResign(fitContent: false)
            initialFrame = frame
        }
        let edge: ReadingTextBoxLayout.Edge = gesture.view === leftResizeHandle ? .left : .right
        let rect = ReadingTextBoxLayout.resizing(initialFrame, edge: edge,
                                                 translationX: gesture.translation(in: canvas).x, in: canvas.bounds)
        let ended = [.ended, .cancelled, .failed].contains(gesture.state)
        applyFrame(frameFittingText(rect, in: canvas.bounds), in: canvas, persist: ended)
    }

    private func adjustWidth(_ edge: ReadingTextBoxLayout.Edge, increase: Bool) {
        guard selected, value?.authorId == model.userID,
              let canvas = superview, !canvas.bounds.isEmpty else { return }
        commitAndResign(fitContent: false)
        let direction: CGFloat = (increase ? 1 : -1) * (edge == .left ? -1 : 1)
        let rect = ReadingTextBoxLayout.resizing(frame, edge: edge, translationX: direction * 16, in: canvas.bounds)
        applyFrame(frameFittingText(rect, in: canvas.bounds), in: canvas, persist: true)
    }
}

/// 화면에 보이는 막대는 작게 유지하고, VoiceOver에서는 위아래 쓸기로도 너비를 조절한다.
@MainActor
private final class TextWidthResizeHandle: UIView {
    static let visibleSize = CGSize(width: 8, height: 32)
    private static let touchSide: CGFloat = 52
    var onAdjust: ((Bool) -> Void)?

    var touchFrame: CGRect {
        CGRect(x: frame.midX - Self.touchSide / 2, y: frame.midY - Self.touchSide / 2,
               width: Self.touchSide, height: Self.touchSide)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = Self.visibleSize.width / 2
        isAccessibilityElement = true
        accessibilityTraits = .adjustable
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func accessibilityIncrement() { onAdjust?(true) }
    override func accessibilityDecrement() { onAdjust?(false) }
}

/// 상자의 반대쪽 끝을 고정하며 페이지 안에서 너비를 제한한다. 저장 모델의 최소 크기도 유지한다.
nonisolated enum ReadingTextBoxLayout {
    enum Edge { case left, right }

    static func resizing(_ initial: CGRect, edge: Edge, translationX: CGFloat, in canvas: CGRect) -> CGRect {
        let minimumWidth = canvas.width * 0.2
        var rect = initial
        switch edge {
        case .left:
            rect.origin.x = min(max(initial.minX + translationX, canvas.minX), initial.maxX - minimumWidth)
            rect.size.width = initial.maxX - rect.minX
        case .right:
            rect.size.width = min(max(initial.width + translationX, minimumWidth), canvas.maxX - initial.minX)
        }
        return rect
    }

    static func fittingHeight(_ rect: CGRect, contentHeight: CGFloat, in canvas: CGRect) -> CGRect {
        var fitted = rect
        fitted.size.height = min(max(contentHeight, canvas.height * 0.075), canvas.height)
        // 하단에서 줄수가 늘면 필요한 만큼 위로 올려, 페이지 안에서 내용을 최대한 보여 준다.
        fitted.origin.y = min(max(rect.minY, canvas.minY), canvas.maxY - fitted.height)
        return fitted
    }
}

/// 기록 위에서 시작한 이동·크기 조절을 먼저 판단한 뒤, 실패한 경우에만 부모가 페이지를 넘긴다.
/// 매 터치마다 현재 뷰 계층으로 판단하므로 재사용되는 페이지에 제스처 의존 관계가 쌓이지 않는다.
@MainActor
enum ReadingAnnotationGesturePriority {
    static func prefersEditing(_ editing: UIGestureRecognizer, over other: UIGestureRecognizer) -> Bool {
        guard editing is UIPanGestureRecognizer, other is UIPanGestureRecognizer,
              let recordView = editing.view, let ancestor = other.view,
              recordView !== ancestor else { return false }
        return recordView.isDescendant(of: ancestor)
    }
}

#if DEBUG
/// 실제 메모 레이어와 메모리 저장소를 사용해 입력·이동·삭제까지 확인하는 프리뷰.
@MainActor
private struct TextAnnotationPreview: View {
    @StateObject private var model: ReadingAnnotationsViewModel

    init(color: ParticipantColor, text: String = "", selected: Bool = true) {
        let participant = Participant(roomId: "text-preview-room", userId: "preview-user", color: color)
        let store = ReadingPreviewStore(participant: participant)
        let model = ReadingAnnotationsViewModel(
            bookID: "text-preview-book", participant: participant, service: store
        )
        let scope = AnnotationScope(roomId: participant.roomId, bookId: "text-preview-book",
                                editionID: "preview-edition", pageKeys: ["preview-page"])
        // Canvas의 비동기 task 실행을 기다리지 않고 처음부터 샘플 메모를 표시한다.
        model.observe(scope)
        model.setTool(.text)
        model.tapPage(pageKey: "preview-page", x: 0.15, y: 0.25)
        if let id = model.selectedID {
            model.updateFrame(id: id, x: 0.15, y: 0.25, width: 0.6, height: 0.28, persist: false)
            if !text.isEmpty { model.updateText(id: id, text: text) }
        }
        if !selected { model.finishEditing() }
        _model = StateObject(wrappedValue: model)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("텍스트 메모")
                .font(.title2.bold())
            Text("텍스트 상자 어디든 드래그해 이동하고, 탭하면 입력할 수 있어요.")
                .font(.callout)
                .foregroundStyle(.secondary)

            ZStack(alignment: .topLeading) {
                Text("함께 읽은 책에는 서로의 생각이 남습니다.\n\n마음에 드는 문장 곁에 나만의 메모를 남겨 보세요.\n\n한 줄의 기록이 다음 사람에게 새로운 이야기가 됩니다.")
                    .font(.system(size: 20))
                    .lineSpacing(14)
                    .padding(24)
                    .allowsHitTesting(false)
                TextAnnotationPreviewLayer(model: model)
            }
            .frame(height: 320)
            .background(Color.surfaceCanvas)

            HStack {
                Button("새 메모") { addNote() }
                Button("선택 해제") { model.finishEditing() }
            }
            .buttonStyle(.bordered)
            .tint(Color(model.color.annotationUIColor))
            Spacer(minLength: 0)
        }
        .padding(32)
        .background(Color.surfaceCanvas)
        .preferredColorScheme(.light)
    }

    private func addNote(text: String = "") {
        model.setTool(.text)
        model.tapPage(pageKey: "preview-page", x: 0.15, y: 0.25)
        guard let id = model.selectedID else { return }
        model.updateFrame(id: id, x: 0.15, y: 0.25, width: 0.6, height: 0.28, persist: false)
        if !text.isEmpty { model.updateText(id: id, text: text) }
    }
}

private struct TextAnnotationPreviewLayer: UIViewRepresentable {
    let model: ReadingAnnotationsViewModel

    func makeUIView(context: Context) -> AnnotationOverlayView {
        AnnotationOverlayView(model: model, pageKey: "preview-page")
    }

    func updateUIView(_ uiView: AnnotationOverlayView, context: Context) {}
}

#Preview("텍스트 메모 · 빈 입력") {
    TextAnnotationPreview(color: .color1)
}

#Preview("텍스트 메모 · 작성 중") {
    TextAnnotationPreview(color: .color2, text: "이 문장을 오래 기억하고 싶어요.")
}

#Preview("텍스트 메모 · 선택 해제") {
    TextAnnotationPreview(color: .color3, text: "함께 읽으니 새로운 생각이 떠올라요.", selected: false)
}
#endif
