import UIKit

/// 기존 페이지 넘김 화면 전체를 확대한다. 본문·텍스트·사진·펜 필기가 같은 배율로 움직인다.
@MainActor
final class EPUBZoomReaderController: UIViewController, UIScrollViewDelegate, UIGestureRecognizerDelegate,
    UIPencilInteractionDelegate, ReadingTextInputVisibilityHandling {
    private let pageController: EPUBPageCurlController
    private let scrollView = UIScrollView()
    private let spreadContainer = UIView()
    private let pencilInteraction = UIPencilInteraction()
    private lazy var pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched(_:)))
    private var previousSize: CGSize?
    private var contentAllowsTurning = true
    private var zoomingEnabled = true
    private var isZooming = false
    private var pinchStartScale: CGFloat = 1
    private var pinchAnchor = CGPoint.zero
    private var pendingPinch: (scale: CGFloat, fingerLocation: CGPoint)?
    private var pinchDisplayLink: CADisplayLink?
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
        // 페이지 넘김과 핀치가 서로 선점하지 않도록 자체 핀치를 쓰고, 확대 렌더링은 UIScrollView에 맡긴다.
        scrollView.pinchGestureRecognizer?.isEnabled = false
        pinch.allowedTouchTypes = fingerTouches
        pinch.delegate = self
        scrollView.addGestureRecognizer(pinch)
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
        stopPinchUpdates()
        textKeyboardAvoidance.stop()
        onPencilDoubleTap = nil
        pencilInteraction.isEnabled = false
        pencilInteraction.delegate = nil
        scrollView.delegate = nil
        scrollView.panGestureRecognizer.isEnabled = false
        pinch.isEnabled = false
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

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        // 두 번째 손가락이 닿으면 핀치가 시작되고 진행 중인 종이 넘김은 중단할 수 있어야 한다.
        (gestureRecognizer === pinch && otherGestureRecognizer is UIPanGestureRecognizer)
            || (otherGestureRecognizer === pinch && gestureRecognizer is UIPanGestureRecognizer)
    }

    @objc private func pinched(_ gesture: UIPinchGestureRecognizer) {
        guard isActive, zoomingEnabled else { return }
        switch gesture.state {
        case .began:
            isZooming = true
            pinchStartScale = scrollView.zoomScale
            pinchAnchor = gesture.location(in: spreadContainer)
            // 배율이 아직 1인 핀치 시작 순간부터 종이 넘김을 막는다.
            updateGestures()
            queuePinch(gesture)
            let link = CADisplayLink(target: PinchFrameTarget(owner: self), selector: #selector(PinchFrameTarget.tick(_:)))
            if let screen = view.window?.windowScene?.screen {
                let maximum = Float(screen.maximumFramesPerSecond)
                link.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, maximum), maximum: maximum, preferred: maximum)
            }
            link.add(to: .main, forMode: .common)
            pinchDisplayLink = link
        case .changed:
            queuePinch(gesture)
        case .ended:
            queuePinch(gesture)
            // 마지막 입력은 다음 프레임을 기다리지 않고 반영해 손을 뗀 배율을 유지한다.
            applyPendingPinch()
            stopPinchUpdates()
            isZooming = false
            updateGestures()
        case .cancelled, .failed:
            stopPinchUpdates()
            isZooming = false
            updateGestures()
        default: break
        }
    }

    private func queuePinch(_ gesture: UIPinchGestureRecognizer) {
        // UIScrollView 안의 터치 좌표에서 스크롤 이동량을 빼면 화면 기준 손가락 위치가 된다.
        let point = gesture.location(in: scrollView)
        let fingerLocation = CGPoint(x: point.x - scrollView.contentOffset.x,
                                     y: point.y - scrollView.contentOffset.y)
        let scale = ReadingZoomPolicy.clampedScale(pinchStartScale * gesture.scale)
        pendingPinch = (scale, fingerLocation)
    }

    private func applyPendingPinch() {
        guard isActive, isZooming, let (scale, fingerLocation) = pendingPinch else { return }
        pendingPinch = nil
        // 한 프레임 안에서 들어온 입력은 최신 값 하나만 사용한다. 배율과 위치를 함께 반영해
        // WebView·필기 전체가 손가락 사이의 같은 지점을 기준으로 움직이게 한다.
        scrollView.setZoomScale(scale, animated: false)
        scrollView.setContentOffset(ReadingZoomPolicy.contentOffset(
            anchor: pinchAnchor, fingerLocation: fingerLocation, viewport: scrollView.bounds.size, scale: scale
        ), animated: false)
    }

    private func stopPinchUpdates() {
        pinchDisplayLink?.invalidate()
        pinchDisplayLink = nil
        pendingPinch = nil
    }

    private func resetZoom() {
        stopPinchUpdates()
        scrollView.setZoomScale(ReadingZoomPolicy.minimumScale, animated: false)
        scrollView.setContentOffset(.zero, animated: false)
        isZooming = false
        updateGestures()
    }

    private func updateGestures() {
        guard isActive else { return }
        let isAtMinimum = ReadingZoomPolicy.isAtMinimum(scrollView.zoomScale)
        // 기본 배율의 종이 넘김은 경계 밖까지 표시하고, 확대된 본문은 기존 화면 안에서 자른다.
        let clipsToBounds = !isAtMinimum || textKeyboardAvoidance.isAvoidingKeyboard
        if scrollView.clipsToBounds != clipsToBounds { scrollView.clipsToBounds = clipsToBounds }
        if pinch.isEnabled != zoomingEnabled {
            pinch.isEnabled = zoomingEnabled
            if !zoomingEnabled {
                stopPinchUpdates()
                isZooming = false
            }
        }
        // 기본 크기에서는 부모 스크롤의 이동이 종이 넘김을 가로채지 않게 한다.
        let canPan = zoomingEnabled && !isAtMinimum && !isZooming
        if scrollView.panGestureRecognizer.isEnabled != canPan {
            scrollView.panGestureRecognizer.isEnabled = canPan
        }
        let canPage = ReadingZoomPolicy.allowsPageTurning(
            scale: scrollView.zoomScale, isZooming: isZooming, contentAllowsTurning: contentAllowsTurning
        )
        if appliedPagingEnabled != canPage {
            appliedPagingEnabled = canPage
            pageController.setPagingEnabled(canPage)
        }
    }

    /// 프레임 콜백이 리더를 강하게 붙잡지 않도록 한다. 화면 종료·쪽 이동 때 링크도 해제한다.
    @MainActor
    private final class PinchFrameTarget: NSObject {
        weak var owner: EPUBZoomReaderController?

        init(owner: EPUBZoomReaderController) { self.owner = owner }

        @objc func tick(_ link: CADisplayLink) {
            guard let owner else { link.invalidate(); return }
            owner.applyPendingPinch()
        }
    }
}
