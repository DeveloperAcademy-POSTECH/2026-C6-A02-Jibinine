import UIKit

/// 기존 페이지 넘김 화면 전체를 확대한다. 본문·텍스트·사진·펜 필기가 같은 배율로 움직인다.
@MainActor
final class EPUBZoomReaderController: UIViewController, UIScrollViewDelegate,
    UIPencilInteractionDelegate, ReadingTextInputVisibilityHandling {
    private let pageController: EPUBPageCurlController
    private let scrollView = UIScrollView()
    private let spreadContainer = UIView()
    private let pencilInteraction = UIPencilInteraction()
    private let pinchTouches = ReadingPinchTouchObserver()
    private var previousSize: CGSize?
    private var contentAllowsTurning = true
    private var zoomingEnabled = true
    private var isZooming = false
    private var hasPinchTouches = false
    private var isResettingZoom = false
    private var appliedPagingEnabled: Bool?
    private var isActive = true
    private lazy var textKeyboardAvoidance = ReadingTextKeyboardAvoidance(viewport: view, scrollView: scrollView) { [weak self] in
        self?.updateGestures()
    }

    var onPencilDoubleTap: (() -> Void)?

    var onPageTurn: ((Int) -> Void)? {
        get { pageController.onPageTurn }
        set { pageController.onPageTurn = newValue }
    }

    var onCurlStateChange: ((Bool) -> Void)? {
        get { pageController.onCurlStateChange }
        set { pageController.onCurlStateChange = newValue }
    }

    var onVoiceOverPageEnd: (() -> Void)? {
        get { pageController.onVoiceOverPageEnd }
        set { pageController.onVoiceOverPageEnd = newValue }
    }

    var onReadingStartFinished: (() -> Void)? {
        get { pageController.onReadingStartFinished }
        set { pageController.onReadingStartFinished = newValue }
    }

    var onInitialLoadingFinished: (() -> Void)? {
        get { pageController.onInitialLoadingFinished }
        set { pageController.onInitialLoadingFinished = newValue }
    }

    func setMemberProgressMarkers(_ markers: [Int: [ReadingMemberProgressMarker]]) {
        pageController.setMemberProgressMarkers(markers)
    }

    /// 음성 명령으로 페이지 넘기기. 실제 넘김은 페이지 컨트롤러가 한다
    func turnPageForVoiceCommand(forward: Bool) -> ReadingVoicePageTurnResult {
        pageController.turnPageForVoiceCommand(forward: forward)
    }

    init(pageCount: Int, selectedPageIndex: Int, displaysTwoPages: Bool,
         focusesReadingStart: Bool = false,
         makePage: @escaping (Int) -> UIViewController) {
        pageController = EPUBPageCurlController(
            pageCount: pageCount, selectedPageIndex: selectedPageIndex,
            displaysTwoPages: displaysTwoPages, focusesReadingStart: focusesReadingStart,
            makePage: makePage
        )
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() {
        view = UIView()
        view.backgroundColor = EPUBReadingAppearance.background
        // 펼침의 양쪽 페이지에서 중복 수신하지 않도록 리더 전체에 한 번만 등록한다.
        pencilInteraction.delegate = self
        view.addInteraction(pencilInteraction)
        scrollView.delegate = self
        scrollView.minimumZoomScale = ReadingZoomPolicy.minimumScale
        scrollView.maximumZoomScale = ReadingZoomPolicy.maximumScale
        scrollView.bouncesZoom = false
        scrollView.bounces = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.delaysContentTouches = false
        // Pencil 입력은 필기에 남겨 두고, 확대와 이동은 손가락 터치만 받는다.
        let fingerTouches = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        scrollView.panGestureRecognizer.allowedTouchTypes = fingerTouches
        scrollView.panGestureRecognizer.maximumNumberOfTouches = 1
        // 배율과 중심점은 UIScrollView의 기본 핀치가 연속적으로 처리한다.
        // 내장 제스처의 delegate는 교체하지 않고, 손가락 수만 별도로 관찰한다.
        scrollView.pinchGestureRecognizer?.allowedTouchTypes = fingerTouches
        pinchTouches.allowedTouchTypes = fingerTouches
        pinchTouches.cancelsTouchesInView = false
        pinchTouches.delaysTouchesBegan = false
        pinchTouches.delaysTouchesEnded = false
        pinchTouches.onPinchTouchesChanged = { [weak self] hasPinchTouches in
            guard let self else { return }
            self.hasPinchTouches = hasPinchTouches
            self.updateGestures()
        }
        scrollView.addGestureRecognizer(pinchTouches)
        view.addSubview(scrollView)
        scrollView.addSubview(spreadContainer)

        addChild(pageController)
        // 접히는 종이와 그림자가 본문 프레임 밖의 상·하단 여백에도 그려질 수 있게 한다.
        pageController.view.clipsToBounds = false
        pageController.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        spreadContainer.addSubview(pageController.view)
        pageController.didMove(toParent: self)
        updateGestures()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let size = view.bounds.size
        guard size.width > 0, size.height > 0 else { return }
        guard size != previousSize else {
            textKeyboardAvoidance.refreshLayout()
            return
        }
        previousSize = size
        // 화면 크기가 바뀌면 새 창 크기를 기본 배율로 삼는다. 필기 기준 좌표는 그대로다.
        textKeyboardAvoidance.beginLayoutChange()
        resetZoom()
        scrollView.frame = view.bounds
        spreadContainer.frame = CGRect(origin: .zero, size: size)
        pageController.view.frame = spreadContainer.bounds
        scrollView.contentSize = size
        pageController.view.layoutIfNeeded()
        textKeyboardAvoidance.endLayoutChange()
        updateGestures()
    }

    func setReadingAccessibilityEnabled(_ enabled: Bool) {
        pageController.setReadingAccessibilityEnabled(enabled)
    }

    func setReduceMotion(_ enabled: Bool) {
        pageController.setReduceMotion(enabled)
    }

    func setInteraction(pageTurningEnabled: Bool, zoomingEnabled: Bool) {
        contentAllowsTurning = pageTurningEnabled
        self.zoomingEnabled = zoomingEnabled
        guard isViewLoaded else { return }
        updateGestures()
    }

    /// 화살표·쪽수 입력에 의한 이동은 확대를 먼저 해제한다. 도구 변경에는 호출하지 않는다.
    func showPage(at index: Int, animated: Bool) {
        guard isActive else { return }
        textKeyboardAvoidance.reset()
        resetZoom()
        pageController.showPage(at: index, animated: animated)
    }

    func stopPaging() {
        isActive = false
        scrollView.stopScrollingAndZooming()
        pinchTouches.onPinchTouchesChanged = nil
        pinchTouches.isEnabled = false
        textKeyboardAvoidance.stop()
        onPencilDoubleTap = nil
        pencilInteraction.isEnabled = false
        pencilInteraction.delegate = nil
        scrollView.delegate = nil
        scrollView.panGestureRecognizer.isEnabled = false
        scrollView.pinchGestureRecognizer?.isEnabled = false
        pageController.stopPaging()
    }

    func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveTap tap: UIPencilInteraction.Tap) {
        guard isActive else { return }
        onPencilDoubleTap?()
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { spreadContainer }

    func prepareTextInput(_ editor: UITextView) {
        textKeyboardAvoidance.prepare(editor)
    }

    func cancelTextInputPreparation(_ editor: UITextView) {
        textKeyboardAvoidance.cancelPreparation(editor)
    }

    func revealTextInput(_ editor: UITextView) {
        guard isActive else { return }
        textKeyboardAvoidance.reveal(editor)
    }

    func endTextInput(_ editor: UITextView) {
        textKeyboardAvoidance.end(editor)
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        updateGestures()
    }

    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
        isZooming = true
        updateGestures()
    }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        isZooming = false
        updateGestures()
    }

    private func resetZoom() {
        // 진행 중인 기본 핀치도 취소해 새 페이지에 이전 확대 입력이 반영되지 않게 한다.
        isResettingZoom = true
        scrollView.stopScrollingAndZooming()
        scrollView.pinchGestureRecognizer?.isEnabled = false
        pinchTouches.isEnabled = false
        isZooming = false
        hasPinchTouches = false
        scrollView.setZoomScale(ReadingZoomPolicy.minimumScale, animated: false)
        scrollView.setContentOffset(.zero, animated: false)
        isResettingZoom = false
        updateGestures()
    }

    private func updateGestures() {
        guard isActive, !isResettingZoom else { return }
        let isAtMinimum = ReadingZoomPolicy.isAtMinimum(scrollView.zoomScale)
        // 기본 배율의 종이 넘김은 경계 밖까지 표시하고, 확대된 본문은 기존 화면 안에서 자른다.
        let clipsToBounds = !isAtMinimum || textKeyboardAvoidance.isAvoidingKeyboard
        if scrollView.clipsToBounds != clipsToBounds { scrollView.clipsToBounds = clipsToBounds }
        if let pinch = scrollView.pinchGestureRecognizer, pinch.isEnabled != zoomingEnabled {
            pinch.isEnabled = zoomingEnabled
            if !zoomingEnabled { isZooming = false }
        }
        if pinchTouches.isEnabled != zoomingEnabled { pinchTouches.isEnabled = zoomingEnabled }
        // 기본 크기에서는 부모 스크롤의 이동이 종이 넘김을 가로채지 않게 한다.
        let canPan = zoomingEnabled && !isAtMinimum && !isZooming && !hasPinchTouches
        if scrollView.panGestureRecognizer.isEnabled != canPan {
            scrollView.panGestureRecognizer.isEnabled = canPan
        }
        let canPage = ReadingZoomPolicy.allowsPageTurning(
            scale: scrollView.zoomScale, isZooming: isZooming || hasPinchTouches, contentAllowsTurning: contentAllowsTurning
        )
        if appliedPagingEnabled != canPage {
            appliedPagingEnabled = canPage
            pageController.setPagingEnabled(canPage)
        }
    }
}

/// 두 손가락이 닿으면 핀치 인식 전부터 종이 넘김을 막는다.
/// 직접 동작을 인식하거나 다른 제스처를 선점하지 않는 관찰자다.
@MainActor
private final class ReadingPinchTouchObserver: UIGestureRecognizer {
    var onPinchTouchesChanged: ((Bool) -> Void)?
    private var trackedTouches = Set<UITouch>()
    private var hadPinchTouches = false

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        trackedTouches.formUnion(touches)
        if trackedTouches.count >= 2 { setPinchTouches(true) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesEnded(touches, with: event)
        finish(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesCancelled(touches, with: event)
        finish(touches)
    }

    private func finish(_ touches: Set<UITouch>) {
        trackedTouches.subtract(touches)
        guard trackedTouches.isEmpty else { return }
        // 한 손가락이 먼저 떨어져도 남은 손가락으로 종이가 넘어가지 않게 마지막까지 유지한다.
        setPinchTouches(false)
        state = .failed
    }

    override func reset() {
        super.reset()
        trackedTouches.removeAll()
        setPinchTouches(false)
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    private func setPinchTouches(_ value: Bool) {
        guard hadPinchTouches != value else { return }
        hadPinchTouches = value
        onPinchTouchesChanged?(value)
    }
}
