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
        return model.tool != .read || model.selectedID != nil ? self : nil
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
        if model.selectedID != nil {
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
            box.accessibilityElementsHidden = usesGroupedVoiceOverMemos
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
    private let resizeHandle = UIImageView()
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
        resizeHandle.image = Self.icon(named: "arrow-right-down")
        resizeHandle.contentMode = .center
        resizeHandle.isUserInteractionEnabled = true
        let resizePan = UIPanGestureRecognizer(target: self, action: #selector(resize(_:)))
        resizePan.maximumNumberOfTouches = 1
        resizePan.delegate = self
        resizeHandle.addGestureRecognizer(resizePan)
        resizeHandle.accessibilityLabel = voiceOver("reading.annotation.resize", "메모 크기 조절 핸들")
        addSubview(resizeHandle)
        for control in [deleteButton as UIView, resizeHandle] {
            control.layer.cornerRadius = 12
            control.layer.borderWidth = 1
        }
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
        if editor.font != font { editor.font = font }
        // 커서 이동/한글 조합 중 서버 snapshot이 와도 editor를 덮어쓰지 않는다.
        if !editor.isFirstResponder, editor.text != value.text { editor.text = value.text }
        placeholder.font = font
        placeholder.textColor = color.withAlphaComponent(0.3)
        placeholder.isHidden = !selected || !editor.text.isEmpty
        deleteButton.backgroundColor = color
        resizeHandle.backgroundColor = color
        deleteButton.tintColor = UIColor(Color.iconOnAccent)
        resizeHandle.tintColor = UIColor(Color.iconOnAccent)
        deleteButton.layer.borderColor = color.cgColor
        resizeHandle.layer.borderColor = color.cgColor
        deleteButton.isHidden = !selected
        resizeHandle.isHidden = !selected
        layer.borderWidth = selected ? 1 : 0
        layer.borderColor = color.cgColor
        blurView.isHidden = !selected
        editor.accessibilityLabel = voiceOver("reading.annotation.text", "페이지 텍스트 메모")
        editor.accessibilityHint = voiceOver("reading.annotation.text.hint", "탭하여 입력하고, 드래그하여 메모를 이동할 수 있어요.")
        deleteButton.accessibilityLabel = voiceOver("reading.annotation.delete", "내 메모 삭제")
        resizeHandle.accessibilityLabel = voiceOver("reading.annotation.resize", "메모 크기 조절 핸들")
        editor.accessibilityValue = own
            ? voiceOver("reading.annotation.own", "내 메모")
            : voiceOver("reading.annotation.other", "다른 참여자의 메모")
        if selected {
            model.registerEditor(id: id) { [weak self] in self?.commitAndResign() }
        } else if editor.isFirstResponder {
            commitAndResign()
        }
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
        resizeHandle.frame = CGRect(x: min(bounds.width - 12, canvas.maxX - frame.minX - 24),
                                    y: min(bounds.height - 12, canvas.maxY - frame.minY - 24), width: 24, height: 24)
        reportInputVisibility()
    }

    // 모서리 바깥으로 나온 원형 컨트롤에도 기존 삭제·크기 조절 동작을 전달한다.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden, alpha > 0.01, isUserInteractionEnabled else { return nil }
        for control in [deleteButton as UIView, resizeHandle] where !control.isHidden {
            if let hit = control.hitTest(convert(point, to: control), with: event) { return hit }
        }
        return super.hitTest(point, with: event)
    }

    func scribbleInteraction(_ interaction: UIScribbleInteraction, shouldBeginAt location: CGPoint) -> Bool {
        // 펜·지우개에서는 메모 위의 Pencil을 손글씨 텍스트 변환에 사용하지 않는다.
        !model.usesDrawingCanvas
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard !model.usesDrawingCanvas || touch.type == .direct else { return false }
        if gestureRecognizer.view === resizeHandle { return selected }
        if gestureRecognizer === moveGesture {
            guard selected, value?.authorId == model.userID else { return false }
            // 삭제와 크기 조절은 각각의 기존 동작으로 처리한다.
            return touch.view !== deleteButton && touch.view?.isDescendant(of: deleteButton) != true
                && touch.view !== resizeHandle && touch.view?.isDescendant(of: resizeHandle) != true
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
        else { model.inspect(id) }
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
        // 한글 조합 중에도 커서 위치는 바뀌므로, 텍스트 저장 여부와 별도로 표시 위치를 갱신한다.
        reportInputVisibility()
        // 'ㅎ → 하 → 한'처럼 조합 중인 글자는 덮어쓰지 않고, 조합이 확정된 뒤 반영한다.
        guard textView.markedTextRange == nil else { return }
        let limited = String(textView.text.prefix(2000))
        if textView.text != limited { textView.text = limited }
        model.updateText(id: id, text: limited)
    }

    func textViewDidEndEditing(_ textView: UITextView) {
        endInputVisibility()
        placeholder.isHidden = !selected || !textView.text.isEmpty
        model.updateText(id: id, text: textView.text)
        if !suppressContentFitting { fitBoxToContent() }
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
        if fitContent { fitBoxToContent() }
    }

    /// 입력 완료 때만 글의 실제 크기를 측정하고, 기존 페이지 비율 좌표로 저장한다.
    private func fitBoxToContent() {
        guard selected, value?.authorId == model.userID,
              !editor.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let canvas = superview, canvas.bounds.width > 0, canvas.bounds.height > 0,
              let font = editor.font else { return }
        let padding = editor.textContainerInset
        let outerPadding: CGFloat = 24
        let maximumTextWidth = max(1, bounds.width - outerPadding - padding.left - padding.right)
        let textBounds = (editor.text as NSString).boundingRect(
            with: CGSize(width: maximumTextWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font], context: nil
        )
        let width = min(canvas.bounds.width, max(canvas.bounds.width * 0.2,
            ceil(textBounds.width) + padding.left + padding.right + outerPadding))
        let editorSize = editor.sizeThatFits(CGSize(width: width - outerPadding,
                                                   height: .greatestFiniteMagnitude))
        let height = min(canvas.bounds.height, max(canvas.bounds.height * 0.075,
                                                   ceil(editorSize.height) + outerPadding))
        guard abs(width - bounds.width) > 0.5 || abs(height - bounds.height) > 0.5 else { return }
        model.updateFrame(id: id, x: frame.minX / canvas.bounds.width, y: frame.minY / canvas.bounds.height,
                          width: width / canvas.bounds.width, height: height / canvas.bounds.height,
                          persist: true)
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

    @objc private func dragNote(_ gesture: UIPanGestureRecognizer) { transformBox(gesture, resizing: false) }
    @objc private func resize(_ gesture: UIPanGestureRecognizer) { transformBox(gesture, resizing: true) }

    /// 드래그 시작 위치에 이동량을 더하고, 손을 놓을 때만 최종 좌표의 저장을 요청한다.
    private func transformBox(_ gesture: UIPanGestureRecognizer, resizing: Bool) {
        guard selected, let canvas = superview, canvas.bounds.width > 0, canvas.bounds.height > 0 else { return }
        if gesture.state == .began {
            // 이동·수동 크기 조절을 시작할 때는 자동 맞춤으로 드래그 기준을 바꾸지 않는다.
            commitAndResign(fitContent: false)
            initialFrame = frame
        }
        let delta = gesture.translation(in: canvas)
        var rect = initialFrame
        if resizing { rect.size.width += delta.x; rect.size.height += delta.y }
        else { rect.origin.x += delta.x; rect.origin.y += delta.y }
        let ended = gesture.state == .ended || gesture.state == .cancelled || gesture.state == .failed
        model.updateFrame(id: id, x: rect.minX / canvas.bounds.width, y: rect.minY / canvas.bounds.height,
                          width: rect.width / canvas.bounds.width, height: rect.height / canvas.bounds.height,
                          persist: ended)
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
