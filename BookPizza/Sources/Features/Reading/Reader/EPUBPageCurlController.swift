//
//  EPUBPageCurlController.swift
//  BookPizza
//

import UIKit
import SwiftUI

/// EPUB 페이지의 내용과 관계없이 한 장 또는 두 장의 종이를 넘기는 컨테이너.
/// 문서나 한 화면의 쪽 수가 바뀌면 새 인스턴스로 교체한다.
final class EPUBPageCurlController: UIPageViewController,
    UIPageViewControllerDataSource, UIPageViewControllerDelegate {

    var onPageTurn: ((Int) -> Void)?

    private let logicalPageCount: Int
    private let displaysTwoPages: Bool
    private let makePage: (Int) -> UIViewController
    private var selectedPageIndex: Int
    private var pages: [Int: EPUBCurlLeafController] = [:]
    private var isTurning = false
    private var isActive = true
    private var selectionRevision: UInt = 0
    private var gestureStartRevision: UInt?
    private var pagingEnabled = true
    private var memberProgressMarkers: [Int: [ReadingMemberProgressMarker]] = [:]
    private var needsInitialVoiceOverFocus = true
    private let initialVoiceOverAnnouncement: String?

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
        announcesResumedReading: Bool = false,
        makePage: @escaping (Int) -> UIViewController
    ) {
        logicalPageCount = max(pageCount, 0)
        self.selectedPageIndex = min(
            max(selectedPageIndex, 0),
            max(logicalPageCount - 1, 0)
        )
        self.displaysTwoPages = displaysTwoPages
        initialVoiceOverAnnouncement = announcesResumedReading ? "이전 페이지부터 이어 읽습니다." : nil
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
        synchronizePages(animated: false)
        disableTapToTurn()
        focusInitialReadingStartIfNeeded()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        disableTapToTurn()
        focusInitialReadingStartIfNeeded()
    }

    func showPage(at index: Int, animated: Bool) {
        guard isActive else { return }
        let target = min(max(index, 0), max(logicalPageCount - 1, 0))
        // 네이티브 드래그가 이미 표시한 쪽수를 Binding으로 돌려받은 것은 이동 명령이 아니다.
        guard target != selectedPageIndex else { return }
        selectedPageIndex = target
        selectionRevision &+= 1

        // 애니메이션 도중의 요청은 선택만 갱신하고, 완료 후 가장 최근 요청을 적용.
        guard !isTurning else { return }
        synchronizePages(animated: animated)
    }

    func stopPaging() {
        isActive = false
        onPageTurn = nil
        dataSource = nil
        delegate = nil
        gestureStartRevision = nil
        pages.removeAll()
    }

    func setPagingEnabled(_ enabled: Bool) {
        pagingEnabled = enabled
        for case let gesture as UIPanGestureRecognizer in gestureRecognizers {
            // 펜·지우개 도구에서도 Pencil 필기는 그대로 두고 한 손가락으로만 종이를 넘긴다.
            gesture.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
            gesture.maximumNumberOfTouches = 1
            if gesture.isEnabled != enabled { gesture.isEnabled = enabled }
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

    /// 선택한 쪽이 속한 펼침을 표시한다. 멀리 떨어진 쪽으로 점프할 때는 넘김 애니메이션을 생략한다.
    private func synchronizePages(animated: Bool) {
        guard isActive, !isTurning else { return }
        let target = selectedSpreadStart
        let current = visibleSpreadStart
        guard current != target || viewControllers?.count != pagesPerSpread else { return }

        let direction: UIPageViewController.NavigationDirection =
            target < (current ?? target) ? .reverse : .forward
        let shouldAnimate = animated
            && current.map { abs(target - $0) == pagesPerSpread } == true
            && view.window != nil
        let controllers: [UIViewController] = (0..<pagesPerSpread).map {
            leaf(at: target + $0)
        }

        isTurning = true
        setViewControllers(
            controllers,
            direction: direction,
            animated: shouldAnimate
        ) { [weak self] _ in
            guard let self, self.isActive else { return }
            self.isTurning = false
            self.prunePages()
            self.disableTapToTurn()
            self.synchronizePages(animated: false)
            self.focusInitialReadingStartIfNeeded()
        }
    }

    private func leaf(at index: Int) -> EPUBCurlLeafController {
        if let cached = pages[index] { return cached }
        let content = index >= 0 && index < logicalPageCount ? makePage(index) : nil
        let placement: ReadingPagePlacement = displaysTwoPages
            ? (index.isMultiple(of: 2) ? .trailing : .leading) : .centered
        let page = EPUBCurlLeafController(logicalIndex: index, content: content, placement: placement)
        page.onContentReady = { [weak self] in self?.focusInitialReadingStartIfNeeded() }
        page.setMemberProgressMarkers(memberProgressMarkers[index] ?? [])
        pages[index] = page
        return page
    }

    private func focusInitialReadingStartIfNeeded() {
        guard needsInitialVoiceOverFocus, UIAccessibility.isVoiceOverRunning,
              isActive, !isTurning, viewIfLoaded?.window != nil,
              let first = visibleSpreadStart, let page = pages[first] else { return }
        if page.focusReadingStartForVoiceOver(announcement: initialVoiceOverAnnouncement, while: { [weak self] in
            guard let self else { return false }
            return self.isActive && !self.isTurning && self.viewIfLoaded?.window != nil
                && self.visibleSpreadStart == first
        }) {
            needsInitialVoiceOverFocus = false
        }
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
        guard isActive else { return }
        prunePages()
        synchronizePages(animated: false)
    }
}

/// 읽기 컨트롤러를 담고, 원본 본문과 무관한 논리 쪽 번호를 보존하는 종이.
private final class EPUBCurlLeafController: UIViewController {
    var onContentReady: (() -> Void)?
    let logicalIndex: Int
    private let content: UIViewController?
    private let placement: ReadingPagePlacement
    private let spineDivider = UIView()
    private var memberMarkers: [ReadingMemberProgressMarker] = []
    private var pageReady = true
    // 한 쪽으로 볼 때도 왼쪽에 표시하고, 두 쪽에서는 각 페이지의 바깥쪽에 표시한다.
    private var indexSide: ReadingMemberProgressIndexView.Side { placement == .leading ? .right : .left }
    private lazy var indexHost = UIHostingController(
        rootView: ReadingMemberProgressIndexView(markers: memberMarkers, side: indexSide)
    )

    func setMemberProgressMarkers(_ markers: [ReadingMemberProgressMarker]) {
        guard memberMarkers != markers else { return }
        memberMarkers = markers
        guard isViewLoaded, content != nil else { return }
        indexHost.rootView = ReadingMemberProgressIndexView(markers: markers, side: indexSide)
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
        (content as? ReadingPagePositioning)?.pagePlacement = placement
        if let loadingPage = content as? ReadingPageReadiness {
            pageReady = loadingPage.isPageReady
            spineDivider.isHidden = placement == .centered || !loadingPage.isPageReady
            loadingPage.onPageReadinessChanged = { [weak self] ready in
                guard let self else { return }
                self.pageReady = ready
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
        view.accessibilityLabel = "\(logicalIndex + 1)쪽"
    }

    func focusReadingStartForVoiceOver(announcement: String?, while isCurrent: @escaping @MainActor () -> Bool) -> Bool {
        guard pageReady, let content, let contentView = content.viewIfLoaded,
              contentView.window != nil else { return false }
        if let html = content as? EPUBHTMLPageController {
            html.focusReadingStartForVoiceOver(announcement: announcement, while: isCurrent)
        } else {
            ReadingVoiceOverFocus.post(to: contentView, announcement: announcement, while: isCurrent)
        }
        return true
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let page = placement.frame(pageSize: EPUBLayoutProfile.shared.pageSize, in: view.bounds)
        if content != nil {
            let width = min(ReadingMemberProgressIndexView.itemWidth, view.bounds.width)
            let height = CGFloat(memberMarkers.count) * ReadingMemberProgressIndexView.itemHeight
                + CGFloat(max(memberMarkers.count - 1, 0)) * ReadingMemberProgressIndexView.itemSpacing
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
