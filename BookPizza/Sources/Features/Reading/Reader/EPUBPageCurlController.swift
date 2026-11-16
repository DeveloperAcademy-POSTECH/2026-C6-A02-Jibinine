//
//  EPUBPageCurlController.swift
//  BookPizza
//

import UIKit
import SwiftUI

/// EPUB 페이지의 내용과 관계없이 한 장 또는 두 장의 종이를 넘기는 컨테이너.
/// 문서나 한 화면의 쪽 수가 바뀌면 새 인스턴스로 교체한다.
final class EPUBPageCurlController: UIPageViewController,
    UIPageViewControllerDataSource, UIPageViewControllerDelegate, UIGestureRecognizerDelegate, ReadingVoiceOverMemoNavigation {

    var onPageTurn: ((Int) -> Void)?
    var onCurlStateChange: ((Bool) -> Void)?
    var onVoiceOverPageEnd: (() -> Void)?
    var onReadingStartFinished: (() -> Void)?
    var onInitialLoadingFinished: (() -> Void)?
    private var hasFinishedInitialLoading = false

    private let logicalPageCount: Int
    private let displaysTwoPages: Bool
    private let makePage: (Int) -> UIViewController
    private var selectedPageIndex: Int
    private var pages: [Int: EPUBCurlLeafController] = [:]
    private let pageFade = ReadingPageFadeTransition()
    private var isTurning = false
    private var isActive = true
    private var selectionRevision: UInt = 0
    private var gestureStartRevision: UInt?
    private var pagingEnabled = true
    private var reduceMotion: Bool
    // 진행 중인 네이티브 넘김을 취소하지 않도록 제스처 방식은 완료 후 바꾼다.
    private var usesReducedMotionPaging: Bool
    private var reducedMotionDragStart: (revision: UInt, spread: Int)?
    private let minimumPageDragDistance: CGFloat = 44
    private lazy var reducedMotionPan: UIPanGestureRecognizer = {
        let gesture = UIPanGestureRecognizer(target: self, action: #selector(handleReducedMotionPan(_:)))
        gesture.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        gesture.maximumNumberOfTouches = 1
        gesture.delegate = self
        return gesture
    }()
    private var isReadingAccessibilityEnabled = true
    private var memberProgressMarkers: [Int: [ReadingMemberProgressMarker]] = [:]
    private var needsInitialVoiceOverFocus = false
    private var hasAppeared = false
    private var initialFocusPending = false
    private var initialFocusRequestID = UUID()
    private let initialVoiceOverAnnouncement: String?
    private var voiceOverObservers: [NSObjectProtocol] = []
    private var pendingVoiceOverPageIndex: Int?
    private var pendingVoiceOverDirection: NavigationDirection = .forward
    private var isAtReadingHead = false
    private var isAtReadingTail = false
    private lazy var previousReadingPage = ReadingPageAccessibilityElement(id: "previous-reading-spread", kind: "pageBoundary", container: view!)
    private lazy var nextReadingPage = ReadingPageAccessibilityElement(id: "next-reading-spread", kind: "pageBoundary", container: view!)

    func setMemberProgressMarkers(_ markers: [Int: [ReadingMemberProgressMarker]]) {
        guard memberProgressMarkers != markers else { return }
        memberProgressMarkers = markers
        for (index, page) in pages {
            page.setMemberProgressMarkers(markers[index] ?? [])
        }
    }

    init(
        pageCount: Int,
        selectedPageIndex: Int,
        displaysTwoPages: Bool,
        focusesReadingStart: Bool = false,
        makePage: @escaping (Int) -> UIViewController
    ) {
        logicalPageCount = max(pageCount, 0)
        self.selectedPageIndex = min(
            max(selectedPageIndex, 0),
            max(logicalPageCount - 1, 0)
        )
        self.displaysTwoPages = displaysTwoPages
        reduceMotion = UIAccessibility.isReduceMotionEnabled
        usesReducedMotionPaging = reduceMotion
        needsInitialVoiceOverFocus = focusesReadingStart && self.selectedPageIndex > 0
        initialVoiceOverAnnouncement = focusesReadingStart ? "이전 페이지부터 이어 읽습니다." : nil
        self.makePage = makePage

        super.init(
            transitionStyle: .pageCurl,
            navigationOrientation: .horizontal,
            options: [
                .spineLocation: displaysTwoPages
                    ? UIPageViewController.SpineLocation.mid.rawValue
                    : UIPageViewController.SpineLocation.min.rawValue
            ]
        )

        isDoubleSided = displaysTwoPages
        delegate = self
        dataSource = logicalPageCount > 0 ? self : nil
        view.backgroundColor = .white
        // 메모 편집도 pan 제스처를 사용하므로 기존 편집 우선권을 그대로 적용할 수 있다.
        view.addGestureRecognizer(reducedMotionPan)
        view.accessibilityElementsHidden = !isReadingAccessibilityEnabled || (needsInitialVoiceOverFocus && UIAccessibility.isVoiceOverRunning)
        observeVoiceOverNavigation()
        synchronizePages(animated: false)
        disableTapToTurn()
        focusInitialReadingStartIfNeeded()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        synchronizePages(animated: false)
        disableTapToTurn()
        // 자식의 본문 준비가 먼저 끝나도, 내비게이션 전환이 뒤로가기로 초점을 덮지 않게 기다린다.
        hasAppeared = false
        pendingVoiceOverPageIndex = nil
        view.accessibilityElementsHidden = !isReadingAccessibilityEnabled || (needsInitialVoiceOverFocus && UIAccessibility.isVoiceOverRunning)
        let identifier = UUID()
        initialFocusRequestID = identifier
        let finishAppearance: () -> Void = { [weak self] in
            guard let self, self.isActive, self.initialFocusRequestID == identifier,
                  self.viewIfLoaded?.window != nil else { return }
            self.hasAppeared = true
            self.finishInitialLoadingIfNeeded()
            self.refreshVoiceOverOrder()
            self.focusInitialReadingStartIfNeeded()
        }
        if let transitionCoordinator, transitionCoordinator.isAnimated,
           transitionCoordinator.animate(alongsideTransition: nil, completion: { context in
               if !context.isCancelled { finishAppearance() }
           }) { return }
        DispatchQueue.main.async(execute: finishAppearance)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        hasAppeared = false
        cancelPageFade()
        initialFocusRequestID = UUID()
        initialFocusPending = false
        pendingVoiceOverPageIndex = nil
        isAtReadingHead = false
        isAtReadingTail = false
        view.accessibilityElementsHidden = !isReadingAccessibilityEnabled
    }

    func showPage(at index: Int, animated: Bool) {
        guard isActive else { return }
        let target = min(max(index, 0), max(logicalPageCount - 1, 0))
        // 네이티브 드래그가 이미 표시한 쪽수를 Binding으로 돌려받은 것은 이동 명령이 아니다.
        guard target != selectedPageIndex else { return }
        if let pending = pendingVoiceOverPageIndex, pending != target {
            pendingVoiceOverPageIndex = nil
            isAtReadingHead = false
            isAtReadingTail = false
            view.accessibilityElementsHidden = !isReadingAccessibilityEnabled
        }
        selectedPageIndex = target
        selectionRevision &+= 1

        // 애니메이션 도중의 요청은 선택만 갱신하고, 완료 후 가장 최근 요청을 적용.
        guard !isTurning else { return }
        synchronizePages(animated: animated)
    }

    func stopPaging() {
        isActive = false
        pageFade.cancel()
        initialFocusRequestID = UUID()
        initialFocusPending = false
        onPageTurn = nil
        onCurlStateChange?(false)
        onCurlStateChange = nil
        onVoiceOverPageEnd = nil
        onReadingStartFinished = nil
        onInitialLoadingFinished = nil
        pendingVoiceOverPageIndex = nil
        for observer in voiceOverObservers { NotificationCenter.default.removeObserver(observer) }
        voiceOverObservers.removeAll()
        reducedMotionPan.isEnabled = false
        reducedMotionPan.delegate = nil
        reducedMotionDragStart = nil
        viewIfLoaded?.accessibilityElementsHidden = false
        dataSource = nil
        delegate = nil
        gestureStartRevision = nil
        pages.removeAll()
    }

    func setReadingAccessibilityEnabled(_ enabled: Bool) {
        guard isReadingAccessibilityEnabled != enabled else { return }
        isReadingAccessibilityEnabled = enabled
        if !enabled {
            // 카드가 열린 뒤 도착하는 본문 초점·자동 넘김 요청을 무효화한다.
            selectionRevision &+= 1
            isAtReadingHead = false
            isAtReadingTail = false
            finishReadingStartWithoutFocus()
        }
        view.accessibilityElementsHidden = !enabled
        if enabled { refreshVoiceOverOrder() }
    }

    func setPagingEnabled(_ enabled: Bool) {
        pagingEnabled = enabled
        updatePagingGestures()
    }

    func setReduceMotion(_ enabled: Bool) {
        guard isActive, reduceMotion != enabled else { return }
        reduceMotion = enabled
        updatePagingGestures()
    }

    private func updatePagingGestures() {
        if !isTurning { usesReducedMotionPaging = reduceMotion }
        let canPage = isActive && pagingEnabled
        for case let gesture as UIPanGestureRecognizer in gestureRecognizers {
            guard gesture !== reducedMotionPan else { continue }
            // 펜·지우개 도구에서도 Pencil 필기는 그대로 두고 한 손가락으로만 종이를 넘긴다.
            gesture.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
            gesture.maximumNumberOfTouches = 1
            let enabled = canPage && !usesReducedMotionPaging
            if gesture.isEnabled != enabled { gesture.isEnabled = enabled }
        }
        let reducedPanEnabled = canPage && usesReducedMotionPaging
        if reducedMotionPan.isEnabled != reducedPanEnabled {
            reducedMotionPan.isEnabled = reducedPanEnabled
        }
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === reducedMotionPan else { return true }
        guard isActive, reduceMotion, pagingEnabled, !isTurning,
              !UIAccessibility.isVoiceOverRunning else { return false }
        let velocity = reducedMotionPan.velocity(in: view)
        return abs(velocity.x) > abs(velocity.y)
    }

    @objc private func handleReducedMotionPan(_ gesture: UIPanGestureRecognizer) {
        switch gesture.state {
        case .began:
            guard let spread = visibleSpreadStart else { return }
            reducedMotionDragStart = (selectionRevision, spread)
        case .ended:
            let start = reducedMotionDragStart
            reducedMotionDragStart = nil
            guard isActive, reduceMotion, pagingEnabled, !isTurning,
                  !UIAccessibility.isVoiceOverRunning, let start,
                  start.revision == selectionRevision, start.spread == visibleSpreadStart else { return }
            let translation = gesture.translation(in: view)
            guard abs(translation.x) >= minimumPageDragDistance,
                  abs(translation.x) > abs(translation.y) else { return }
            let target = start.spread + (translation.x < 0 ? pagesPerSpread : -pagesPerSpread)
            guard target >= 0, target < logicalPageCount else { return }
            showPage(at: target, animated: false)
            // 프로그래밍 방식 교체는 네이티브 드래그 delegate를 거치지 않아 진도·메모 구독을 여기서 갱신한다.
            onPageTurn?(target)
        case .cancelled, .failed:
            reducedMotionDragStart = nil
        default:
            break
        }
    }

    private var pagesPerSpread: Int {
        displaysTwoPages ? 2 : 1
    }

    private var selectedSpreadStart: Int {
        displaysTwoPages ? selectedPageIndex - selectedPageIndex % 2 : selectedPageIndex
    }

    private var leafCount: Int {
        if displaysTwoPages {
            // 홀수 쪽수의 마지막 오른쪽은 빈 종이. 빈 문서도 가운데 책등은 두 장 필요.
            return max(logicalPageCount + logicalPageCount % 2, 2)
        }
        return max(logicalPageCount, 1)
    }

    private var visibleSpreadStart: Int? {
        viewControllers?
            .compactMap { ($0 as? EPUBCurlLeafController)?.logicalIndex }
            .min()
    }

    /// 선택한 펼침을 표시한다. 페이지 말림은 인접한 펼침으로 이동할 때만 사용한다.
    private func synchronizePages(animated: Bool) {
        guard isActive, !isTurning else { return }
        let target = selectedSpreadStart
        let current = visibleSpreadStart
        guard current != target || viewControllers?.count != pagesPerSpread else { return }

        let direction: UIPageViewController.NavigationDirection =
            target < (current ?? target) ? .reverse : .forward
        let shouldAnimate = animated
            && !reduceMotion
            && current.map { abs(target - $0) == pagesPerSpread } == true
            && view.window != nil
        let controllers = (0..<pagesPerSpread).map {
            leaf(at: target + $0)
        }
        // 손가락 넘김과 쪽수 입력은 animated=false여도 동작 줄이기의 페이드를 사용한다.
        let snapshot = reduceMotion && current != nil && hasAppeared
            ? pageFade.begin(in: view) : nil

        isTurning = true
        if shouldAnimate { onCurlStateChange?(true) }
        setViewControllers(
            controllers,
            direction: direction,
            animated: shouldAnimate
        ) { [weak self] _ in
            guard let self, self.isActive else { return }
            if let snapshot {
                self.pageFade.revealWhenReady(snapshot, isReady: {
                    controllers.allSatisfy { $0.isContentReady || $0.hasContentFailed }
                }, completion: { [weak self] in
                    self?.finishPageTransition()
                })
            } else {
                self.finishPageTransition()
            }
        }
        pageFade.refresh()
    }

    private func finishPageTransition() {
        guard isActive else { return }
        isTurning = false
        onCurlStateChange?(false)
        prunePages()
        finishInitialLoadingIfNeeded()
        disableTapToTurn()
        synchronizePages(animated: false)
        focusInitialReadingStartIfNeeded()
        refreshVoiceOverOrder()
        finishVoiceOverPageTurnIfReady()
    }

    private func cancelPageFade() {
        guard pageFade.isActive else { return }
        pageFade.cancel()
        isTurning = false
        onCurlStateChange?(false)
        disableTapToTurn()
    }

    private func leaf(at index: Int) -> EPUBCurlLeafController {
        if let cached = pages[index] { return cached }
        let content = index >= 0 && index < logicalPageCount ? makePage(index) : nil
        let placement: ReadingPagePlacement = displaysTwoPages
            ? (index.isMultiple(of: 2) ? .trailing : .leading) : .centered
        let page = EPUBCurlLeafController(logicalIndex: index, content: content, placement: placement)
        page.onContentReady = { [weak self] in
            self?.pageFade.refresh()
            self?.finishInitialLoadingIfNeeded()
            self?.refreshVoiceOverOrder()
            self?.focusInitialReadingStartIfNeeded()
            self?.finishVoiceOverPageTurnIfReady()
        }
        page.onContentUnavailable = { [weak self] in
            guard let self else { return }
            self.pageFade.refresh()
            if let first = self.visibleSpreadStart,
               index >= first, index < first + self.pagesPerSpread {
                // 실패 안내까지 로딩 화면으로 가리지 않는다.
                self.finishInitialLoadingIfNeeded()
            }
            let isInitialTarget = self.needsInitialVoiceOverFocus && self.selectedPageIndex == index
            let isPendingTarget = self.pendingVoiceOverPageIndex.map {
                index >= $0 && index < min($0 + self.pagesPerSpread, self.logicalPageCount)
            } ?? false
            // 화면 밖에 미리 만든 쪽의 실패가 현재 안내나 책장 넘김을 취소하지 않게 한다.
            if isInitialTarget || isPendingTarget { self.finishReadingStartWithoutFocus() }
        }
        page.setMemberProgressMarkers(memberProgressMarkers[index] ?? [])
        pages[index] = page
        return page
    }

    private func finishInitialLoadingIfNeeded() {
        guard isActive, !hasFinishedInitialLoading, hasAppeared, !isTurning else { return }
        let visible = visibleReadingPages
        guard !visible.isEmpty,
              visible.contains(where: \.hasContentFailed) || visible.allSatisfy(\.isContentReady) else { return }
        hasFinishedInitialLoading = true
        onInitialLoadingFinished?()
    }

    private func focusInitialReadingStartIfNeeded() {
        guard needsInitialVoiceOverFocus, !initialFocusPending, canFocusInitialReading, UIAccessibility.isVoiceOverRunning,
              let first = visibleSpreadStart, let page = pages[selectedPageIndex] else { return }
        // 저장된 쪽이 오른쪽이면 그 쪽에서 시작한다. 항상 펼침의 왼쪽으로 돌아가지 않는다.
        let readingPageIndex = selectedPageIndex
        let identifier = UUID()
        initialFocusRequestID = identifier
        initialFocusPending = true
        let started = page.focusReadingStartForVoiceOver(announcement: initialVoiceOverAnnouncement, while: { [weak self] in
            guard let self else { return false }
            return self.initialFocusRequestID == identifier && self.canFocusInitialReading
                && self.visibleSpreadStart == first && self.selectedPageIndex == readingPageIndex
        }, willFocusContent: { [weak self] in
            guard let self else { return }
            self.view.accessibilityElementsHidden = !self.isReadingAccessibilityEnabled
        }, completion: { [weak self] _ in
            guard let self, self.isActive, self.initialFocusRequestID == identifier else { return }
            self.initialFocusPending = false
            // 제한된 초점 시도가 끝났으면 도구 탐색을 다시 허용하고, 늦은 콜백이 독서를 되감지 않게 한다.
            self.needsInitialVoiceOverFocus = false
            self.view.accessibilityElementsHidden = !self.isReadingAccessibilityEnabled
            self.onReadingStartFinished?()
        })
        if !started { initialFocusPending = false }
    }

    private var canFocusInitialReading: Bool {
        guard isActive, hasAppeared, !isTurning, isReadingAccessibilityEnabled,
              UIApplication.shared.applicationState == .active,
              viewIfLoaded?.window != nil else { return false }
        var ancestor: UIViewController? = self
        while let current = ancestor {
            if current.presentedViewController != nil { return false }
            ancestor = current.parent
        }
        return true
    }

    func readingMemosDidOpen() {
        // 메모를 열었다면 이미 본문을 탐색 중이다. 초기 초점 작업이 복귀 위치를 덮지 않게 끝낸다.
        needsInitialVoiceOverFocus = false
        initialFocusRequestID = UUID()
        initialFocusPending = false
        view.accessibilityElementsHidden = !isReadingAccessibilityEnabled
        onReadingStartFinished?()
    }

    private var visibleReadingPages: [EPUBCurlLeafController] {
        (viewControllers ?? []).compactMap { $0 as? EPUBCurlLeafController }
            .filter { $0.logicalIndex < logicalPageCount }.sorted { $0.logicalIndex < $1.logicalIndex }
    }

    private func finishReadingStartWithoutFocus() {
        initialFocusRequestID = UUID()
        initialFocusPending = false
        needsInitialVoiceOverFocus = false
        pendingVoiceOverPageIndex = nil
        view.accessibilityElementsHidden = !isReadingAccessibilityEnabled
        onReadingStartFinished?()
    }

    private func observeVoiceOverNavigation() {
        // 페이드 중 앱을 벗어나면 VoiceOver 초점은 앱으로 돌아온 뒤 이어서 처리한다.
        voiceOverObservers.append(NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshVoiceOverOrder()
                self?.focusInitialReadingStartIfNeeded()
                self?.finishVoiceOverPageTurnIfReady()
            }
        })
        previousReadingPage.readingText = "이전 페이지 넘기기"
        previousReadingPage.onActivate = { [weak self] in self?.turnPreviousPageForVoiceOver() ?? false }
        nextReadingPage.readingText = "다음 페이지 넘기기"
        nextReadingPage.onActivate = { [weak self] in self?.turnNextPageForVoiceOver() ?? false }
        voiceOverObservers.append(NotificationCenter.default.addObserver(
            forName: UIAccessibility.elementFocusedNotification, object: nil, queue: .main
        ) { [weak self] notification in
            MainActor.assumeIsolated {
                guard let focused = notification.userInfo?[UIAccessibility.focusedElementUserInfoKey] as? NSObject else { return }
                self?.handleVoiceOverFocus(focused)
            }
        })
        voiceOverObservers.append(NotificationCenter.default.addObserver(
            forName: UIAccessibility.voiceOverStatusDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.isAtReadingHead = false
                self?.isAtReadingTail = false
                if !UIAccessibility.isVoiceOverRunning { self?.finishReadingStartWithoutFocus() }
                else if self?.needsInitialVoiceOverFocus == true { self?.view.accessibilityElementsHidden = true }
                self?.refreshVoiceOverOrder()
                self?.focusInitialReadingStartIfNeeded()
            }
        })
    }

    private func handleVoiceOverFocus(_ focused: NSObject) {
        guard isActive, UIAccessibility.isVoiceOverRunning else { return }
        guard canFocusInitialReading else {
            isAtReadingHead = false
            isAtReadingTail = false
            return
        }
        if focused === nextReadingPage || focused === previousReadingPage {
            let forward = focused === nextReadingPage
            // 본문의 끝·시작에서 들어온 경계만 자동으로 넘긴다. 툴바에서 들어오면 이동하지 않는다.
            let shouldTurn = forward ? isAtReadingTail : isAtReadingHead
            isAtReadingHead = false
            isAtReadingTail = false
            if shouldTurn {
                let revision = selectionRevision
                let spread = visibleSpreadStart
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.selectionRevision == revision, self.visibleSpreadStart == spread,
                          (UIAccessibility.focusedElement(using: .notificationVoiceOver) as? NSObject)
                            === (forward ? self.nextReadingPage : self.previousReadingPage) else { return }
                    _ = self.turnPageForVoiceOver(forward: forward)
                }
            }
            return
        }
        let pages = visibleReadingPages
        if let native = focused as? ReadingPageAccessibilityElement {
            isAtReadingHead = native === pages.first?.readingAccessibilityElements.first
            isAtReadingTail = native === pages.last?.readingAccessibilityElements.last
        } else {
            // 본문 밖의 사진 메모·진도 표시도 탐색할 수 있게 같은 페이지 안에서는 경계 상태를 유지한다.
            let inFirst = pages.first.map { containsAccessibilityElement(focused, in: $0.view) } ?? false
            let inLast = pages.last.map { containsAccessibilityElement(focused, in: $0.view) } ?? false
            if !inFirst { isAtReadingHead = false }
            else if pages.first?.readingAccessibilityElements.isEmpty == true { isAtReadingHead = true }
            if !inLast { isAtReadingTail = false }
            else if pages.last?.readingAccessibilityElements.isEmpty == true { isAtReadingTail = true }
        }
    }

    private func containsAccessibilityElement(_ element: NSObject, in root: UIView) -> Bool {
        var current: NSObject? = element
        var seen = Set<ObjectIdentifier>()
        while let object = current, seen.insert(ObjectIdentifier(object)).inserted, seen.count < 32 {
            if let candidate = object as? UIView, candidate === root || candidate.isDescendant(of: root) { return true }
            if let accessible = object as? UIAccessibilityElement { current = accessible.accessibilityContainer as? NSObject }
            else if let view = object as? UIView { current = view.superview }
            else { break }
        }
        // WebKit·SwiftUI 프록시는 공개 container가 없을 수 있어 현재 쪽의 실제 프레임도 확인한다.
        let frame = element.accessibilityFrame
        let overlap = frame.intersection(root.accessibilityFrame)
        return !overlap.isNull && frame.width > 1 && frame.height > 1
            && overlap.width * overlap.height >= frame.width * frame.height * 0.8
    }

    private func refreshVoiceOverOrder() {
        guard isActive, isReadingAccessibilityEnabled else { return }
        guard UIAccessibility.isVoiceOverRunning else { view.accessibilityElements = nil; return }
        let pages = visibleReadingPages
        var ordered: [Any] = pages.compactMap(\.viewIfLoaded)
        if let first = visibleSpreadStart, pages.allSatisfy(\.isReadyForVoiceOver) {
            if first > 0 { ordered.insert(previousReadingPage, at: 0) }
            if first + pagesPerSpread < logicalPageCount { ordered.append(nextReadingPage) }
        }
        view.accessibilityElements = ordered
        previousReadingPage.accessibilityFrameInContainerSpace = CGRect(x: 0, y: 0, width: 44, height: 44)
        nextReadingPage.accessibilityFrameInContainerSpace = CGRect(x: max(0, view.bounds.maxX - 44),
                                                                   y: max(0, view.bounds.maxY - 44), width: 44, height: 44)
    }

    @discardableResult
    private func turnPreviousPageForVoiceOver() -> Bool {
        turnPageForVoiceOver(forward: false)
    }

    @discardableResult
    private func turnNextPageForVoiceOver() -> Bool {
        turnPageForVoiceOver(forward: true)
    }

    /// 음성 명령("다음 페이지" / "이전 페이지")으로 넘긴다
    /// - VoiceOver 스와이프 넘김과 같은 길(turnPageForVoiceOver)을 써서, 넘긴 뒤 새 페이지 본문으로 초점이 가 바로 읽는다
    /// - 못 넘긴 이유를 나눠 돌려준다: 끝 페이지면 "마지막 페이지예요"라고 알려줄 수 있게
    func turnPageForVoiceCommand(forward: Bool) -> ReadingVoicePageTurnResult {
        guard let first = visibleSpreadStart else { return .unavailable }
        let target = first + (forward ? pagesPerSpread : -pagesPerSpread)
        if target < 0 { return .firstPage }
        if target >= logicalPageCount { return .lastPage }
        return turnPageForVoiceOver(forward: forward) ? .turned : .unavailable
    }

    @discardableResult
    private func turnPageForVoiceOver(forward: Bool) -> Bool {
        guard UIAccessibility.isVoiceOverRunning, canFocusInitialReading, pagingEnabled,
              pendingVoiceOverPageIndex == nil, let first = visibleSpreadStart else { return false }
        let target = first + (forward ? pagesPerSpread : -pagesPerSpread)
        guard target >= 0, target < logicalPageCount else { return false }
        isAtReadingHead = false
        isAtReadingTail = false
        pendingVoiceOverPageIndex = target
        pendingVoiceOverDirection = forward ? .forward : .reverse
        view.accessibilityElementsHidden = true
        showPage(at: target, animated: true)
        // setViewControllers는 사용자 드래그 delegate를 호출하지 않으므로 진도와 메모 구독도 한 번 갱신한다.
        onPageTurn?(target)
        return true
    }

    private func finishVoiceOverPageTurnIfReady() {
        guard let target = pendingVoiceOverPageIndex, canFocusInitialReading,
              visibleSpreadStart == target, visibleReadingPages.allSatisfy(\.isReadyForVoiceOver),
              let destination = pendingVoiceOverDirection == .reverse ? visibleReadingPages.last : visibleReadingPages.first else { return }
        let reverse = pendingVoiceOverDirection == .reverse
        let revision = selectionRevision
        pendingVoiceOverPageIndex = nil
        view.accessibilityElementsHidden = !isReadingAccessibilityEnabled
        refreshVoiceOverOrder()
        let isCurrent: @MainActor () -> Bool = { [weak self] in
            guard let self else { return false }
            return self.canFocusInitialReading && self.visibleSpreadStart == target && self.selectionRevision == revision
        }
        if reverse {
            // 역방향 넘김은 이전 펼침의 오른쪽 끝으로 돌아가야 읽기 순서가 이어진다.
            _ = destination.focusReadingEndForVoiceOver(while: isCurrent, completion: { _ in })
        } else {
            _ = destination.focusReadingStartForVoiceOver(announcement: nil, while: isCurrent,
                                                         willFocusContent: {}, completion: { _ in })
        }
    }

    func continuationAfterMemos(from owner: UIViewController) -> ReadingVoiceOverPageContinuation {
        guard isActive, hasAppeared, !isTurning else { return .waiting }
        var ancestor: UIViewController? = owner
        var currentLeaf: EPUBCurlLeafController?
        while let current = ancestor, current !== self {
            if let leaf = current as? EPUBCurlLeafController { currentLeaf = leaf }
            ancestor = current.parent
        }
        guard ancestor === self, let currentLeaf else { return .pageEnd }
        // 가로 펼침의 왼쪽 끝이라면 아직 보이는 오른쪽 페이지의 본문부터 이어 읽는다.
        guard let next = viewControllers?.compactMap({ $0 as? EPUBCurlLeafController })
            .first(where: { $0.logicalIndex == currentLeaf.logicalIndex + 1 }),
              next.logicalIndex < logicalPageCount else { return .pageEnd }
        guard let content = next.readingContentView, content.window != nil else { return .waiting }
        return .content(content)
    }

    func focusPageNavigationAfterMemos() {
        guard isActive, hasAppeared, !isTurning else { return }
        onVoiceOverPageEnd?()
    }

    private func prunePages() {
        let start = visibleSpreadStart ?? selectedSpreadStart
        let lowerBound = max(start - pagesPerSpread, 0)
        let upperBound = min(start + pagesPerSpread * 2 - 1, leafCount - 1)
        pages = pages.filter { $0.key >= lowerBound && $0.key <= upperBound }
    }

    /// 책 위를 누르는 동작은 메모에 쓰고, 책장은 드래그로만 넘기도록 기본 탭 넘김을 끈다.
    private func disableTapToTurn() {
        // 본문 탭은 키보드 닫기 등에 사용하고, 종이는 드래그로만 넘긴다.
        gestureRecognizers.compactMap { $0 as? UITapGestureRecognizer }
            .forEach { $0.isEnabled = false }
        setPagingEnabled(pagingEnabled)
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerBefore viewController: UIViewController
    ) -> UIViewController? {
        guard isActive, logicalPageCount > 0,
              let page = viewController as? EPUBCurlLeafController,
              page.logicalIndex > 0 else { return nil }
        return leaf(at: page.logicalIndex - 1)
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerAfter viewController: UIViewController
    ) -> UIViewController? {
        guard isActive, logicalPageCount > 0,
              let page = viewController as? EPUBCurlLeafController,
              page.logicalIndex + 1 < leafCount else { return nil }
        // 두 쪽 모드도 UIKit이 앞/뒤 종이를 차례로 요청하므로 한 장씩 반환.
        return leaf(at: page.logicalIndex + 1)
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        willTransitionTo pendingViewControllers: [UIViewController]
    ) {
        guard isActive else { return }
        isTurning = true
        onCurlStateChange?(true)
        gestureStartRevision = selectionRevision
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        didFinishAnimating finished: Bool,
        previousViewControllers: [UIViewController],
        transitionCompleted completed: Bool
    ) {
        guard isActive else { return }

        // 취소한 드래그는 쪽수를 바꾸지 않음. 드래그 중 입력된 새 선택도 덮어쓰지 않음.
        if completed,
           gestureStartRevision == selectionRevision,
           let first = visibleSpreadStart,
           first >= 0, first < logicalPageCount {
            selectedPageIndex = first
            onPageTurn?(first)
        }

        gestureStartRevision = nil
        // Binding 반영 중 SwiftUI가 재진입해도 네이티브 전환 도중 새 애니메이션을 시작하지 않는다.
        isTurning = false
        onCurlStateChange?(false)
        guard isActive else { return }
        disableTapToTurn()
        prunePages()
        synchronizePages(animated: false)
        refreshVoiceOverOrder()
    }
}

/// 읽기 컨트롤러를 담고, 원본 본문과 무관한 논리 쪽 번호를 보존하는 종이.
private final class EPUBCurlLeafController: UIViewController {
    var onContentReady: (() -> Void)?
    var onContentUnavailable: (() -> Void)?
    let logicalIndex: Int
    private let content: UIViewController?
    private let placement: ReadingPagePlacement
    private let spineDivider = UIView()
    private var memberMarkers: [ReadingMemberProgressMarker] = []
    /// 책갈피에 적용한 페이지 표시 배율
    private var indexScale: CGFloat = 1
    private var pageReady = true
    var isContentReady: Bool { pageReady }
    private(set) var hasContentFailed = false
    var readingContentView: UIView? { isReadyForVoiceOver ? content?.viewIfLoaded : nil }
    var isReadyForVoiceOver: Bool {
        pageReady && (content as? EPUBHTMLPageController)?.isReadyForVoiceOver != false
    }
    var readingAccessibilityElements: [ReadingPageAccessibilityElement] {
        (content as? EPUBHTMLPageController)?.readingAccessibilityElements ?? []
    }
    // 한 쪽으로 볼 때도 왼쪽에 표시하고, 두 쪽에서는 각 페이지의 바깥쪽에 표시한다.
    private var indexSide: ReadingMemberProgressIndexView.Side { placement == .leading ? .right : .left }
    private lazy var indexHost = UIHostingController(
        rootView: ReadingMemberProgressIndexView(markers: memberMarkers, side: indexSide)
    )

    func setMemberProgressMarkers(_ markers: [ReadingMemberProgressMarker]) {
        guard memberMarkers != markers else { return }
        memberMarkers = markers
        guard isViewLoaded, content != nil else { return }
        indexHost.rootView = ReadingMemberProgressIndexView(markers: markers, side: indexSide, scale: indexScale)
        indexHost.view.isHidden = markers.isEmpty || !pageReady
        view.setNeedsLayout()
    }

    init(logicalIndex: Int, content: UIViewController?, placement: ReadingPagePlacement) {
        self.logicalIndex = logicalIndex
        self.content = content
        self.placement = placement
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        view = UIView()
        view.backgroundColor = .white
        // 각 종이와 필기 레이어는 이 경계에서 잘려 반대쪽 페이지로 넘어가지 않는다.
        view.clipsToBounds = true
        // 고정된 오버레이 대신 종이에 포함시켜, 넘기는 종이와 함께 가려지고 움직이게 한다.
        spineDivider.backgroundColor = UIColor(named: "color-semantic/border-subtle")
        spineDivider.isUserInteractionEnabled = false
        spineDivider.isAccessibilityElement = false
        spineDivider.isHidden = placement == .centered
        view.addSubview(spineDivider)
        guard let content else { return }
        (content as? EPUBHTMLPageController)?.onReadingContentUnavailable = { [weak self] in
            self?.hasContentFailed = true
            self?.onContentUnavailable?()
        }
        (content as? ReadingPagePositioning)?.pagePlacement = placement
        if let loadingPage = content as? ReadingPageReadiness {
            pageReady = loadingPage.isPageReady
            spineDivider.isHidden = placement == .centered || !loadingPage.isPageReady
            loadingPage.onPageReadinessChanged = { [weak self] ready in
                guard let self else { return }
                self.pageReady = ready
                if ready { self.hasContentFailed = false }
                self.spineDivider.isHidden = self.placement == .centered || !ready
                self.indexHost.view.isHidden = !ready || self.memberMarkers.isEmpty
                if ready { self.onContentReady?() }
            }
        }

        addChild(content)
        content.view.translatesAutoresizingMaskIntoConstraints = false
        view.insertSubview(content.view, belowSubview: spineDivider)
        NSLayoutConstraint.activate([
            content.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            content.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            content.view.topAnchor.constraint(equalTo: view.topAnchor),
            content.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        content.didMove(toParent: self)
        addChild(indexHost)
        indexHost.safeAreaRegions = []
        indexHost.view.backgroundColor = .clear
        indexHost.view.isHidden = memberMarkers.isEmpty || !pageReady
        view.addSubview(indexHost.view)
        indexHost.didMove(toParent: self)
        view.accessibilityElements = [content.view!, indexHost.view!]
        view.accessibilityLabel = VoiceOverLocalization(isVoiceOverEnabled: UIAccessibility.isVoiceOverRunning)("reading.pages.number", "\(logicalIndex + 1)쪽")
    }

    func focusReadingStartForVoiceOver(announcement: String?, while isCurrent: @escaping @MainActor () -> Bool,
                                      willFocusContent: @escaping @MainActor () -> Void,
                                      completion: @escaping @MainActor (Bool) -> Void) -> Bool {
        guard isReadyForVoiceOver, let content, let contentView = content.viewIfLoaded,
              contentView.window != nil else { return false }
        if let html = content as? EPUBHTMLPageController {
            html.focusReadingStartForVoiceOver(announcement: announcement, while: isCurrent,
                                              willFocusContent: willFocusContent, completion: completion)
        } else {
            willFocusContent()
            guard let first = ReadingVoiceOverFocus.firstReadingElement(in: contentView,
                                                                       viewport: contentView.accessibilityFrame) else { return false }
            Task { @MainActor in
                // 소감 페이지에는 앞쪽에서 이어지는 본문 문단이 없다.
                completion(await ReadingVoiceOverFocus.post(to: first, announcement: nil, while: isCurrent))
            }
        }
        return true
    }

    func focusReadingEndForVoiceOver(while isCurrent: @escaping @MainActor () -> Bool,
                                    completion: @escaping @MainActor (Bool) -> Void) -> Bool {
        guard isReadyForVoiceOver, let contentView = content?.viewIfLoaded, contentView.window != nil,
              let last = readingAccessibilityElements.last
                ?? ReadingVoiceOverFocus.lastReadingElement(in: contentView, viewport: contentView.accessibilityFrame) else { return false }
        Task { @MainActor in
            completion(await ReadingVoiceOverFocus.post(to: last, announcement: nil, while: isCurrent))
        }
        return true
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let page = placement.frame(pageSize: EPUBLayoutProfile.shared.pageSize, in: view.bounds)
        if content != nil {
            // 본문과 같은 표시 배율로 책갈피 크기를 맞춘다.
            let scale = page.width / EPUBLayoutProfile.shared.width
            if indexScale != scale {
                indexScale = scale
                indexHost.rootView = ReadingMemberProgressIndexView(markers: memberMarkers, side: indexSide, scale: scale)
            }
            let size = ReadingMemberProgressIndexView.size(count: memberMarkers.count, scale: scale)
            let width = min(size.width, view.bounds.width)
            let height = size.height
            // 본문의 고정 비율 여백과 무관하게 각 종이의 화면 바깥쪽 끝에 붙인다.
            let x = indexSide == .left ? view.bounds.minX : view.bounds.maxX - width
            // 두 쪽 보기에서는 상단 도구와 거리를 더 두고, 낮은 창에서는 기존 위치까지만 되돌린다.
            let minimumY = page.minY + 48
            let preferredY = page.minY + (placement == .centered ? 48 : 96)
            let y = min(preferredY, max(minimumY, view.bounds.maxY - height))
            indexHost.view.frame = CGRect(x: x, y: y, width: width, height: height)
        }
        guard placement != .centered else { return }
        // 양쪽 종이에 선을 절반씩 그려, 펼쳤을 때는 기존 두께의 한 줄로 보인다.
        let halfWidth = 0.5 / max(traitCollection.displayScale, 1)
        let height = page.height * 0.8
        let x = placement == .trailing ? view.bounds.maxX - halfWidth : view.bounds.minX
        spineDivider.frame = CGRect(x: x, y: page.midY - height / 2,
                                    width: halfWidth, height: height)
    }
}

#if DEBUG
private struct ReadingIndexPageTurnPreview: UIViewControllerRepresentable {
    var displaysTwoPages = false

    func makeUIViewController(context: Context) -> EPUBPageCurlController {
        let controller = EPUBPageCurlController(pageCount: 3, selectedPageIndex: 0, displaysTwoPages: displaysTwoPages) { index in
            UIHostingController(rootView: VStack(alignment: .leading, spacing: 20) {
                Text("\(index + 1)쪽").font(.title2.bold())
                Text("책장을 넘기면 인덱스도 페이지와 함께 움직입니다.")
                Text("캐릭터를 누르면 멤버의 닉네임을 확인할 수 있어요.")
                Spacer()
            }.padding(32).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Color.white))
        }
        controller.setMemberProgressMarkers([
            0: [ReadingMemberProgressMarker(id: "tomato", character: .tomato, nickname: "토미")],
            1: [ReadingMemberProgressMarker(id: "basil", character: .basil, nickname: "바즈")]
        ])
        return controller
    }

    func updateUIViewController(_ controller: EPUBPageCurlController, context: Context) {}
}

#Preview("멤버 진도 · 한 쪽 보기") {
    ReadingIndexPageTurnPreview()
}

#Preview("멤버 진도 · 두 쪽 보기") {
    ReadingIndexPageTurnPreview(displaysTwoPages: true)
        .frame(width: 1100, height: 600)
}
#endif
