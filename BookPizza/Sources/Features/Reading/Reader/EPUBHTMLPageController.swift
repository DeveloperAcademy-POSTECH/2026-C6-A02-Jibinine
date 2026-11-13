//
//  EPUBHTMLPageController.swift
//  BookPizza
//

import UIKit
import ReadiumShared
import WebKit

@MainActor
enum ReadingVoiceOverPageContinuation {
    case content(UIView)
    case waiting
    case pageEnd
}

@MainActor
protocol ReadingVoiceOverMemoNavigation: AnyObject {
    func readingMemosDidOpen()
    func continuationAfterMemos(from owner: UIViewController) -> ReadingVoiceOverPageContinuation
    func focusPageNavigationAfterMemos()
}

/// WebKit 레이아웃은 항상 기준 크기. 화면 크기가 바뀔 때 본문을 재배치하지 않고 축소/확대만 함.
@MainActor
final class EPUBHTMLPageController: UIViewController, WKNavigationDelegate, ReadingPagePositioning, ReadingPageReadiness {
    var onPageReadinessChanged: ((Bool) -> Void)?
    var onReadingContentUnavailable: (() -> Void)?
    var isReadyForVoiceOver: Bool {
        isPageReady && (!UIAccessibility.isVoiceOverRunning || paragraphMemos?.hasReadingSnapshot != false)
    }
    var readingAccessibilityElements: [ReadingPageAccessibilityElement] { paragraphMemos?.readingElements ?? [] }
    private(set) var isPageReady = false {
        didSet { onPageReadinessChanged?(isPageReady) }
    }
    var pagePlacement: ReadingPagePlacement = .centered {
        didSet {
            lastLayoutSize = nil
            if isViewLoaded { view.setNeedsLayout() }
        }
    }
    private let server: EPUBResourceServer
    private let layout: EPUBLayoutProfile
    private let webView: WKWebView
    // 본문과 메모를 함께 담는다. 이 컨테이너 하나만 확대·축소해야 둘의 위치가 어긋나지 않는다.
    private let pageContainer = UIView()
    private let annotationOverlay: AnnotationOverlayView?
    private let initialPage: (Link, Int)?
    private var continuation: CheckedContinuation<Int, Error>?
    private var timeout: Task<Void, Never>?
    private var requestID = UUID()
    private var column: Int?
    private var activeNavigation: WKNavigation?
    private let errorLabel = UILabel()
    private let loadingCover = UIView()
    private let loadingIndicator = DoughLoadingIndicatorView(size: .large)
    private var initialPreparationTask: Task<Void, Never>?
    private var initialTaskID = UUID()
    private var didPrepareInitialPage = false
    private var lastLayoutSize: CGSize?
    private var fixedViewport: CGSize?
    private var voiceOverFocusTask: Task<Void, Never>?
    private var paragraphMemos: ReadingParagraphMemoCoordinator?
    private var lifecycleObservers: [NSObjectProtocol] = []
    private var isVisible = false
    private var backgroundRevision: UInt = 0
    private var needsRecovery = false
    private var automaticRecoveryAttempts = 0

    init(server: EPUBResourceServer, layout: EPUBLayoutProfile, page: (Link, Int)? = nil,
         annotations: ReadingAnnotationsViewModel? = nil, annotationPageKey: String? = nil) {
        self.server = server
        self.layout = layout
        initialPage = page
        webView = server.makeWebView(layout: layout, page: page?.0)
        if let annotations, let annotationPageKey {
            annotationOverlay = AnnotationOverlayView(model: annotations, pageKey: annotationPageKey)
        } else { annotationOverlay = nil }
        super.init(nibName: nil, bundle: nil)
        webView.navigationDelegate = self
        observeApplicationLifecycle()
        if !server.isFixedLayout, page != nil, let annotations, let annotationPageKey {
            let coordinator = ReadingParagraphMemoCoordinator(owner: self, model: annotations,
                                                             pageKey: annotationPageKey, webView: webView,
                                                             readingContainer: pageContainer)
            coordinator.onGroupingChanged = { [weak self] grouped in
                self?.annotationOverlay?.usesGroupedVoiceOverMemos = grouped
            }
            coordinator.onReadingElementsChanged = { [weak self] elements in
                guard let self else { return }
                let managesReading = UIAccessibility.isVoiceOverRunning && self.paragraphMemos != nil
                self.webView.accessibilityElementsHidden = managesReading
                if let elements {
                    var ordered: [Any] = elements
                    if let overlay = self.annotationOverlay { ordered.append(overlay) }
                    self.pageContainer.accessibilityElements = ordered
                } else if managesReading {
                    self.pageContainer.accessibilityElements = self.annotationOverlay.map { [$0] } ?? []
                } else { self.pageContainer.accessibilityElements = nil }
                if self.isPageReady { self.onPageReadinessChanged?(true) }
            }
            paragraphMemos = coordinator
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        for observer in lifecycleObservers { NotificationCenter.default.removeObserver(observer) }
    }

    private func observeApplicationLifecycle() {
        lifecycleObservers.append(NotificationCenter.default.addObserver(
            forName: UIApplication.willResignActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.backgroundRevision &+= 1
                // 백그라운드에서 멈춘 WebKit 프레임을 기다리며 시간 초과시키지 않는다.
                // prepare()가 앱 복귀 후 현재 HTML만 다시 준비한다.
                if self.continuation != nil {
                    self.finish(.failure(EPUBReadingError.renderingStopped))
                    self.webView.stopLoading()
                }
            }
        })
        lifecycleObservers.append(NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isVisible else { return }
                self.automaticRecoveryAttempts = 0
                if self.needsRecovery { self.recoverVisiblePageIfNeeded() }
                else { self.startInitialPreparationIfNeeded() }
            }
        })
    }

    private func recoverVisiblePageIfNeeded() {
        guard isVisible, viewIfLoaded?.window != nil, UIApplication.shared.applicationState == .active,
              initialPage != nil, needsRecovery, initialPreparationTask == nil,
              automaticRecoveryAttempts < 1 else { return }
        automaticRecoveryAttempts += 1
        needsRecovery = false
        PerformanceSignpost.loadingEvent("EPUB.PageRecovery")
        startInitialPreparationIfNeeded()
    }

    override func loadView() {
        let container = UIView()
        container.backgroundColor = .white
        container.clipsToBounds = true
        pageContainer.clipsToBounds = true
        pageContainer.accessibilityElementsHidden = true
        pageContainer.addSubview(webView)
        if let annotationOverlay { pageContainer.addSubview(annotationOverlay) }
        container.addSubview(pageContainer)
        loadingCover.backgroundColor = .white
        loadingCover.accessibilityElementsHidden = true
        loadingCover.addSubview(loadingIndicator)
        container.addSubview(loadingCover)
        errorLabel.textAlignment = .center
        errorLabel.numberOfLines = 0
        errorLabel.textColor = .secondaryLabel
        errorLabel.font = .preferredFont(forTextStyle: .body)
        errorLabel.isHidden = true
        container.addSubview(errorLabel)
        view = container
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        isVisible = true
        if !loadingCover.isHidden && errorLabel.isHidden { loadingIndicator.startAnimating() }
        automaticRecoveryAttempts = 0
        if needsRecovery { recoverVisiblePageIfNeeded() }
        else { startInitialPreparationIfNeeded() }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        isVisible = true
        if needsRecovery { recoverVisiblePageIfNeeded() }
        else { startInitialPreparationIfNeeded() }
        if paragraphMemos != nil, UIAccessibility.isVoiceOverRunning { webView.accessibilityElementsHidden = true }
        paragraphMemos?.setVisible(true)
    }

    private func startInitialPreparationIfNeeded() {
        // UIKit이 캐시에 미리 만든 화면 밖 페이지에서는 WebKit 프레임을 기다리지 않음.
        guard isVisible, UIApplication.shared.applicationState == .active,
              let (link, column) = initialPage,
              !didPrepareInitialPage, initialPreparationTask == nil else { return }
        let identifier = UUID()
        initialTaskID = identifier
        initialPreparationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                _ = try await self.prepare(link: link, column: column)
                try Task.checkCancellation()
                guard self.initialTaskID == identifier else { return }
                guard self.isPageReady else { throw EPUBReadingError.renderingStopped }
                self.didPrepareInitialPage = true
                self.needsRecovery = false
            } catch is CancellationError {
            } catch {
                guard self.initialTaskID == identifier else { return }
                self.errorLabel.text = "페이지를 표시하지 못했어요."
                self.errorLabel.accessibilityLabel = VoiceOverLocalization(isVoiceOverEnabled: UIAccessibility.isVoiceOverRunning)("reading.document.pageDisplayFailed", "페이지를 표시하지 못했어요.")
                self.errorLabel.isHidden = false
                self.loadingIndicator.stopAnimating()
                self.onReadingContentUnavailable?()
            }
            if self.initialTaskID == identifier {
                self.initialPreparationTask = nil
                self.recoverVisiblePageIfNeeded()
            }
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        isVisible = false
        loadingIndicator.stopAnimating()
        paragraphMemos?.setVisible(false)
        voiceOverFocusTask?.cancel()
        voiceOverFocusTask = nil
        guard initialPage != nil else { return }
        initialTaskID = UUID()
        initialPreparationTask?.cancel()
        initialPreparationTask = nil
        if !didPrepareInitialPage { cancelPreparation() }
    }

    /// 좌우 로딩 순서와 관계없이 현재 보이는 첫 페이지에만 초기 초점을 요청한다.
    func focusReadingStartForVoiceOver(announcement: String?, while isCurrent: @escaping @MainActor () -> Bool,
                                      willFocusContent: @escaping @MainActor () -> Void,
                                      completion: @escaping @MainActor (Bool) -> Void) {
        voiceOverFocusTask?.cancel()
        let identifier = requestID
        voiceOverFocusTask = Task { @MainActor [weak self] in
            var didFocus = false
            defer { completion(didFocus) }
            guard let self, self.isPageReady, UIAccessibility.isVoiceOverRunning, isCurrent() else { return }
            // 저장된 쪽이라는 이유만으로 안내하지 않는다. 첫 문단이 이전 단에서 이어지는지 먼저 확인한다.
            let nativeStart = self.readingAccessibilityElements.first
            let start: Any?
            if nativeStart != nil { start = nil }
            else {
                start = try? await self.webView.callAsyncJavaScript(Self.focusFirstReadingParagraphScript,
                                                                  arguments: ["focus": false], in: nil, contentWorld: .defaultClient)
            }
            guard !Task.isCancelled, self.requestID == identifier, UIAccessibility.isVoiceOverRunning, isCurrent() else { return }
            let continuesParagraph = nativeStart?.continuesFromPreviousPage
                ?? ((start as? [String: Any])?["continuesFromPreviousPage"] as? Bool == true)
            if continuesParagraph, let announcement {
                var didAnnounce = false
                for attempt in 0..<2 {
                    guard !Task.isCancelled, UIAccessibility.isVoiceOverRunning, isCurrent() else { return }
                    if await ReadingVoiceOverAnnouncement().speak(announcement, while: isCurrent) {
                        didAnnounce = true
                        break
                    }
                    if attempt == 0 {
                        do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
                    }
                }
                // 중단·시간 초과는 완료가 아니다. 본문 초점으로 안내를 덮어쓰지 않는다.
                guard didAnnounce else { return }
            }
            guard !Task.isCancelled, self.requestID == identifier, UIAccessibility.isVoiceOverRunning, isCurrent() else { return }
            if continuesParagraph, announcement != nil { nativeStart?.useResumeTextOnce() }
            willFocusContent()
            if let nativeStart {
                didFocus = await ReadingVoiceOverFocus.post(to: nativeStart, announcement: nil, while: isCurrent)
                return
            }
            // WKWebView의 DOM 초점도 실제 첫 문단에 맞춘다. 본문 전체나 화면 좌표를 초점으로 쓰지 않는다.
            _ = try? await self.webView.callAsyncJavaScript(Self.focusFirstReadingParagraphScript,
                                                           arguments: ["focus": true], in: nil, contentWorld: .defaultClient)
            var focusRequests = 0
            // HTML 준비 직후에는 WebKit의 접근성 요소가 아직 생성되지 않았을 수 있다.
            for attempt in 0..<40 {
                await Task.yield()
                guard !Task.isCancelled, self.requestID == identifier,
                      self.isPageReady, self.viewIfLoaded?.window != nil,
                      UIAccessibility.isVoiceOverRunning, isCurrent() else { return }
                self.view.layoutIfNeeded()
                if let first = self.firstVisibleReadingElement() {
                    focusRequests += 1
                    didFocus = await ReadingVoiceOverFocus.post(to: first, announcement: nil, while: isCurrent)
                    if didFocus || focusRequests >= 3 { return }
                }
                if attempt < 39 {
                    do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
                }
            }
            // 웹뷰 컨테이너로 대체하면 VoiceOver가 화면의 뒤로가기부터 선택할 수 있어 요청하지 않는다.
        }
    }

    static let focusFirstReadingParagraphScript = #"""
    const viewport = document.getElementById("bp-viewport");
    const root = document.getElementById("bp-flow") || document.body;
    const bounds = (viewport || document.documentElement).getBoundingClientRect();
    const selector = "p, h1, h2, h3, h4, h5, h6, li, blockquote, figcaption";
    const candidates = [...root.querySelectorAll(selector)];
    for (const element of candidates) {
        if (element.querySelector(selector) || element.closest('[aria-hidden="true"], [hidden]') || !element.textContent.trim()) continue;
        const style = getComputedStyle(element);
        if (style.visibility === "hidden" || style.display === "none") continue;
        const rects = [...element.getClientRects()];
        const visible = rects.some(rect =>
            Math.min(rect.right, bounds.right) - Math.max(rect.left, bounds.left) > 1 &&
            Math.min(rect.bottom, bounds.bottom) - Math.max(rect.top, bounds.top) > 1);
        if (!visible) continue;
        const continuesFromPreviousPage = (window.__bpLayout?.column || 0) > 0 &&
            rects.some(rect => rect.left < bounds.left - 1);
        if (focus) {
            if (!element.hasAttribute("tabindex")) element.setAttribute("tabindex", "-1");
            element.focus({ preventScroll: true });
        }
        return { continuesFromPreviousPage, text: element.textContent.trim() };
    }
    return null;
    """#

    /// 현재 페이지에 보이는 웹 본문 요소 중 위쪽·왼쪽에 있는 것을 찾는다.
    /// 화면 밖의 단, 툴바, 필기 레이어는 대상에 포함하지 않는다.
    private func firstVisibleReadingElement() -> NSObject? {
        if let first = readingAccessibilityElements.first { return first }
        let viewport = webView.accessibilityFrame.intersection(pageContainer.accessibilityFrame)
        return ReadingVoiceOverFocus.firstReadingElement(in: webView, viewport: viewport)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let size = view.bounds.size
        guard size.width > 0, size.height > 0 else { return }
        // 입력/포커스 갱신만으로 같은 책의 기준 프레임과 배율을 다시 설정하지 않는다.
        guard size != lastLayoutSize else { return }
        lastLayoutSize = size
        let pageFrame = pagePlacement.frame(pageSize: layout.pageSize, in: view.bounds)
        let scale = pageFrame.width / layout.width
        // 본문과 메모를 같은 좌표계에서 한 번에 변환한다.
        pageContainer.bounds = CGRect(origin: .zero, size: layout.pageSize)
        pageContainer.center = CGPoint(x: pageFrame.midX, y: pageFrame.midY)
        pageContainer.transform = CGAffineTransform(scaleX: scale, y: scale)
        if let viewport = fixedViewport {
            positionFixedPage(viewport: viewport)
        } else {
            webView.frame = pageContainer.bounds
        }
        annotationOverlay?.frame = pageContainer.bounds
        annotationOverlay?.displayScale = scale
        loadingCover.frame = view.bounds
        loadingIndicator.center = CGPoint(x: size.width / 2, y: size.height / 2)
        errorLabel.frame = view.bounds.insetBy(dx: 24, dy: 24)
    }

    /// HTML과 폰트·이미지가 준비될 때까지 기다린다. 반환값은 이 HTML의 분할 페이지 수다.
    /// column이 있으면 해당 쪽을 표시하고, 없으면 전체 쪽수만 측정한다.
    func prepare(link: Link, column: Int? = nil) async throws -> Int {
        let name: StaticString = column == nil ? "EPUB.MeasureHTML" : "EPUB.PageReady"
        return try await PerformanceSignpost.measureLoading(name) {
            // 새 백그라운드 전환으로 중단된 준비만 복귀 후 다시 한다. 같은 오류는 반복하지 않는다.
            while true {
                while UIApplication.shared.applicationState != .active {
                    try Task.checkCancellation()
                    try await Task.sleep(for: .milliseconds(100))
                }
                let revision = backgroundRevision
                do { return try await prepareContent(link: link, column: column) }
                catch {
                    try Task.checkCancellation()
                    guard backgroundRevision != revision else { throw error }
                    PerformanceSignpost.loadingEvent("EPUB.PreparationResumed")
                }
            }
        }
    }

    private func prepareContent(link: Link, column: Int?) async throws -> Int {
        guard !server.isFixedLayout || column == nil || column == 0 else {
            throw EPUBReadingError.invalidPagination
        }
        cancelPreparation()
        loadViewIfNeeded()
        isPageReady = false
        paragraphMemos?.pageWillReload()
        pageContainer.accessibilityElementsHidden = true
        let url = try server.url(for: link)
        let identifier = UUID()
        requestID = identifier
        self.column = column
        errorLabel.isHidden = true
        // WebKit을 숨기지 않고 흰 덮개를 올려 레이아웃 계산은 계속 실행되게 함.
        loadingCover.isHidden = false
        if isVisible { loadingIndicator.startAnimating() }
        if server.isFixedLayout {
            let viewport = try await server.fixedViewport(for: link)
            try Task.checkCancellation()
            guard requestID == identifier else { throw CancellationError() }
            fixedViewport = viewport
            // 화면 밖에서 미리 준비되는 쪽도 원본 크기로 로딩한다.
            positionFixedPage(viewport: viewport)
        }
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                self.continuation = continuation
                self.timeout = Task { @MainActor [weak self] in
                    do { try await Task.sleep(for: .seconds(25)) } catch { return }
                    guard let self, self.requestID == identifier else { return }
                    self.finish(.failure(EPUBReadingError.layoutTimedOut))
                }
                activeNavigation = webView.load(URLRequest(url: url))
            }
        } onCancel: { [weak self] in
            Task { @MainActor in
                guard let self, self.requestID == identifier else { return }
                self.cancelPreparation()
            }
        }
    }

    private func positionFixedPage(viewport: CGSize) {
        let frame = EPUBFixedPageLayout.frame(viewport: viewport, in: layout.pageSize)
        webView.bounds = CGRect(origin: .zero, size: viewport)
        webView.center = CGPoint(x: frame.midX, y: frame.midY)
        webView.transform = CGAffineTransform(scaleX: frame.width / viewport.width,
                                            y: frame.height / viewport.height)
    }

    /// 이전 로딩과 대기 중인 작업을 함께 끝내, 책 변경·페이지 이탈 때 결과가 섞이지 않게 한다.
    func cancelPreparation() {
        loadingIndicator.stopAnimating()
        voiceOverFocusTask?.cancel()
        voiceOverFocusTask = nil
        requestID = UUID()
        timeout?.cancel()
        timeout = nil
        let pending = continuation
        continuation = nil
        activeNavigation = nil
        webView.stopLoading()
        pending?.resume(throwing: CancellationError())
    }

    private func finish(_ result: Result<Int, Error>) {
        guard let pending = continuation else { return }
        loadingIndicator.stopAnimating()
        continuation = nil
        timeout?.cancel()
        timeout = nil
        if case .success = result {
            loadingCover.isHidden = true
            // 쪽수 측정용 WebView는 화면 뒤에 붙어 있어도 VoiceOver에는 노출하지 않는다.
            pageContainer.accessibilityElementsHidden = initialPage == nil
            isPageReady = true
            paragraphMemos?.pageReady()
        }
        pending.resume(with: result)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard continuation != nil, navigation === activeNavigation else { return }
        let identifier = requestID
        if server.isFixedLayout {
            prepareFixedPage(identifier: identifier)
            return
        }
        let pageScript = column.map { layout.pageScript(column: $0) } ?? EPUBLayoutProfile.measureScript
        #if DEBUG
        let metricsScript = EPUBLayoutProfile.layoutMetricsScript
        #else
        let metricsScript = "const metrics = null;"
        #endif
        // JS 내부의 실제 소요 시간을 같은 응답에 담아 추가 WebKit 왕복 없이 기록한다.
        let script = """
        const count = await (async () => { \(pageScript) })();
        \(metricsScript)
        return { count, timings: window.__bpLayout.timings, metrics };
        """
        webView.callAsyncJavaScript(script, arguments: [:], in: nil, in: .defaultClient) {
            [weak self] result in
            guard let self, self.requestID == identifier, self.continuation != nil else { return }
            switch result {
            case .success(let value):
                guard let response = value as? [String: Any],
                      let number = response["count"] as? NSNumber,
                      number.intValue > 0, number.intValue <= 5000 else {
                    self.finish(.failure(EPUBReadingError.invalidPagination))
                    return
                }
                if let timings = response["timings"] as? [String: Any] {
                    let detail = ["stylesMs", "fontsMs", "imagesMs", "visibleImagesMs", "decodedImages", "framesMs", "scanMs", "scanCalls", "reusedCount"].map {
                        "\($0)=\((timings[$0] as? NSNumber)?.doubleValue ?? 0)"
                    }.joined(separator: " ")
                    PerformanceSignpost.loadingEvent("EPUB.HTMLTimings", detail: detail)
                }
                #if DEBUG
                if var metrics = response["metrics"] as? [String: Any] {
                    metrics["os"] = ProcessInfo.processInfo.operatingSystemVersionString
                    metrics["appBuild"] = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
                    metrics["html"] = webView.url?.path ?? "unknown"
                    metrics["count"] = number.intValue
                    metrics["webViewWidth"] = Double(webView.bounds.width)
                    metrics["webViewHeight"] = Double(webView.bounds.height)
                    metrics["webViewZoom"] = Double(webView.scrollView.zoomScale)
                    if let data = try? JSONSerialization.data(withJSONObject: metrics, options: [.sortedKeys]),
                       let detail = String(data: data, encoding: .utf8) {
                        PerformanceSignpost.loadingEvent("EPUB.LayoutMetrics", detail: detail)
                    }
                }
                #endif
                self.finishWithAccessibleContent(number.intValue, identifier: identifier)
            case .failure(let error):
                self.finish(.failure(error))
            }
        }
    }

    private func prepareFixedPage(identifier: UUID) {
        webView.callAsyncJavaScript(EPUBFixedPageLayout.readinessScript, arguments: [:], in: nil, in: .defaultClient) {
            [weak self] result in
            guard let self, self.requestID == identifier, self.continuation != nil else { return }
            switch result {
            case .success(let value):
                guard let dimensions = value as? [String: Any],
                      let width = dimensions["width"] as? NSNumber,
                      let height = dimensions["height"] as? NSNumber,
                      let viewport = EPUBFixedPageLayout.viewport(width: width.doubleValue, height: height.doubleValue) else {
                    self.finish(.failure(EPUBReadingError.unsupportedLayout))
                    return
                }
                self.fixedViewport = viewport
                self.lastLayoutSize = nil
                self.view.setNeedsLayout()
                self.view.layoutIfNeeded()
                self.finishWithAccessibleContent(1, identifier: identifier)
            case .failure(let error):
                self.finish(.failure(error))
            }
        }
    }

    /// 읽기용 WebView에서만 접근성 속성을 보완한다. EPUB 원본·본문 텍스트는 수정하지 않는다.
    private func finishWithAccessibleContent(_ count: Int, identifier: UUID) {
        // 표시 후 VoiceOver를 켜도 장식 문자에 초점이 가지 않도록 읽기 페이지에는 항상 적용한다.
        guard initialPage != nil else {
            finish(.success(count))
            return
        }
        webView.callAsyncJavaScript(Self.voiceOverContentScript, arguments: [:], in: nil, in: .defaultClient) {
            [weak self] _ in
            guard let self, self.requestID == identifier, self.continuation != nil else { return }
            // 접근성 보완 실패 때문에 정상적인 책 표시까지 실패시키지는 않는다.
            self.finish(.success(count))
        }
    }

    static let voiceOverContentScript = #"""
    function isPlaceholderOnly(value) {
        const text = (value || "").trim();
        // 🙝🙟(Ornamental Dingbats)는 EPUB의 문단 구분 장식이며, 지원하지 않는 폰트에서는 □□로 보인다.
        return text.length > 0 && /^[\s\uFFFD\uFFFC\u25A0\u25A1\u25A2\u25A3\u25AF\u2588\u{1F650}-\u{1F67F}]+$/u.test(text);
    }
    // 문장과 섞인 기호나 명시적인 접근성 이름이 있는 요소는 건드리지 않는다.
    for (const element of document.querySelectorAll("p, span, div, h1, h2, h3, h4, h5, h6, li, figcaption")) {
        if (element.hasAttribute("aria-label") || element.hasAttribute("aria-labelledby")) continue;
        if (element.hasAttribute("role") || element.hasAttribute("tabindex") ||
            element.closest("a, button, input, textarea, select, [contenteditable='true']")) continue;
        // 장식이 span/em 등으로 감싸져 있어도 건너뛰되, 의미 있는 이미지·컨트롤은 보존한다.
        if (element.querySelector("img, svg, a, button, input, textarea, select, [aria-label], [aria-labelledby], [role], [tabindex]")) continue;
        if (isPlaceholderOnly(element.textContent)) element.setAttribute("aria-hidden", "true");
    }
    for (const image of document.images) {
        if (image.hasAttribute("aria-label") || image.hasAttribute("aria-labelledby")) continue;
        const role = (image.getAttribute("role") || "").toLowerCase();
        const alt = image.getAttribute("alt");
        if (role === "presentation" || role === "none" || alt !== null && !alt.trim()) {
            image.setAttribute("aria-hidden", "true");
        } else if (alt === null || isPlaceholderOnly(alt)) {
            // 고정형 EPUB은 이미지 자체가 본문일 수 있으므로 무조건 숨기지 않는다.
            image.setAttribute("alt", "본문 이미지");
        }
    }
    return true;
    """#

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        guard navigation === activeNavigation else { return }
        finish(.failure(error))
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        guard navigation === activeNavigation else { return }
        finish(.failure(error))
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        didPrepareInitialPage = false
        needsRecovery = true
        isPageReady = false
        PerformanceSignpost.loadingEvent("EPUB.WebProcessTerminated")
        if continuation != nil { finish(.failure(EPUBReadingError.renderingStopped)) }
        else {
            errorLabel.text = "페이지를 다시 열어 주세요."
            errorLabel.accessibilityLabel = VoiceOverLocalization(isVoiceOverEnabled: UIAccessibility.isVoiceOverRunning)("reading.document.pageReopen", "페이지를 다시 열어 주세요.")
            errorLabel.isHidden = false
            onReadingContentUnavailable?()
        }
        recoverVisiblePageIfNeeded()
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        // 본문 밖으로 이동하는 링크와 팝업을 차단한다.
        let isLocal = navigationAction.request.url?.scheme == EPUBResourceServer.scheme
        decisionHandler(isLocal && navigationAction.navigationType == .other ? .allow : .cancel)
    }
}

@MainActor
enum ReadingVoiceOverFocus {
    /// 전달받은 본문 안에서만 탐색한다. 툴바·메모·버튼·웹뷰 컨테이너는 선택하지 않는다.
    static func firstReadingElement(in root: UIView, viewport: CGRect) -> NSObject? {
        readingElement(in: root, viewport: viewport, fromEnd: false)
    }

    static func lastReadingElement(in root: UIView, viewport: CGRect) -> NSObject? {
        readingElement(in: root, viewport: viewport, fromEnd: true)
    }

    private static func readingElement(in root: UIView, viewport: CGRect, fromEnd: Bool) -> NSObject? {
        guard !viewport.isNull, !viewport.isEmpty else { return nil }
        var visited = Set<ObjectIdentifier>()
        var candidates: [(element: NSObject, frame: CGRect)] = []
        func visit(_ element: NSObject, depth: Int) {
            guard depth < 32, visited.count < 2048,
                  visited.insert(ObjectIdentifier(element)).inserted,
                  !element.accessibilityElementsHidden, !(element is AnnotationOverlayView) else { return }
            if let view = element as? UIView, view.isHidden || view.alpha <= 0.01 { return }
            var children = (element.accessibilityElements ?? []).compactMap { $0 as? NSObject }
            if children.isEmpty {
                let count = element.accessibilityElementCount()
                if count > 0, count != NSNotFound {
                    children = (0..<min(count, 512)).compactMap { element.accessibilityElement(at: $0) as? NSObject }
                }
            }
            if children.isEmpty, let view = element as? UIView { children = view.subviews }
            let previousCount = candidates.count
            for child in children { visit(child, depth: depth + 1) }
            let traits = element.accessibilityTraits
            let isReadingContent = traits.contains(.staticText) || traits.contains(.header)
                || traits.contains(.image) || traits.contains(.link)
            guard candidates.count == previousCount, element !== root,
                  element.isAccessibilityElement, isReadingContent, !traits.contains(.button),
                  !(element.accessibilityLabel ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            let frame = element.accessibilityFrame.intersection(viewport)
            guard !frame.isNull, frame.width > 1, frame.height > 1 else { return }
            candidates.append((element, frame))
        }
        visit(root, depth: 0)
        let isBefore: ((element: NSObject, frame: CGRect), (element: NSObject, frame: CGRect)) -> Bool = {
            if abs($0.frame.minY - $1.frame.minY) > 2 { return $0.frame.minY < $1.frame.minY }
            return $0.frame.minX < $1.frame.minX
        }
        return (fromEnd ? candidates.max(by: isBefore) : candidates.min(by: isBefore))?.element
    }

    @discardableResult
    static func post(to element: NSObject, announcement: String?, while isCurrent: @escaping @MainActor () -> Bool) async -> Bool {
        guard !Task.isCancelled, UIAccessibility.isVoiceOverRunning, isCurrent() else { return false }
        if let announcement {
            _ = await ReadingVoiceOverAnnouncement().speak(announcement, while: isCurrent)
        }
        guard !Task.isCancelled, UIAccessibility.isVoiceOverRunning, isCurrent() else { return false }
        // 새 읽기 화면의 시작이다. 메모에서 돌아올 때 쓰는 layoutChanged와 구분한다.
        return await ReadingVoiceOverInitialFocus().move(to: element, while: isCurrent)
    }
}

/// 초점 요청을 보냈다는 이유만으로 완료하지 않고, VoiceOver가 본문을 선택했는지 확인한다.
@MainActor
private final class ReadingVoiceOverInitialFocus {
    private var continuation: CheckedContinuation<Bool, Never>?
    private var observer: NSObjectProtocol?
    private var timeout: Task<Void, Never>?
    private var target: NSObject?
    private var isCurrent: (@MainActor () -> Bool)?

    func move(to target: NSObject, while isCurrent: @escaping @MainActor () -> Bool) async -> Bool {
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                guard !Task.isCancelled, UIAccessibility.isVoiceOverRunning, isCurrent() else {
                    continuation.resume(returning: false)
                    return
                }
                if Self.matches(UIAccessibility.focusedElement(using: .notificationVoiceOver) as? NSObject, target) {
                    continuation.resume(returning: true)
                    return
                }
                self.continuation = continuation
                self.target = target
                self.isCurrent = isCurrent
                observer = NotificationCenter.default.addObserver(
                    forName: UIAccessibility.elementFocusedNotification, object: nil, queue: .main
                ) { [weak self] notification in
                    // .main 큐에서 받은 UIKit 객체를 다른 작업으로 넘기지 않고 그 자리에서 확인한다.
                    MainActor.assumeIsolated {
                        guard let self, self.isCurrent?() == true, let target = self.target,
                              Self.matches(notification.userInfo?[UIAccessibility.focusedElementUserInfoKey] as? NSObject, target) else { return }
                        self.finish(true)
                    }
                }
                timeout = Task { @MainActor [weak self] in
                    for _ in 0..<20 {
                        do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
                        guard !Task.isCancelled, UIAccessibility.isVoiceOverRunning, isCurrent() else {
                            self?.finish(false)
                            return
                        }
                        if Self.matches(UIAccessibility.focusedElement(using: .notificationVoiceOver) as? NSObject, target) {
                            self?.finish(true)
                            return
                        }
                    }
                    self?.finish(false)
                }
                UIAccessibility.post(notification: .screenChanged, argument: target)
            }
        } onCancel: { [weak self] in
            Task { @MainActor [weak self] in self?.finish(false) }
        }
    }

    private static func matches(_ focused: NSObject?, _ target: NSObject) -> Bool {
        guard let focused else { return false }
        if focused === target || focused.isEqual(target) { return true }
        // WebKit가 동일한 문단의 접근성 객체를 새로 만들 수 있어 이름과 위치도 함께 비교한다.
        let label = (target.accessibilityLabel ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let frame = target.accessibilityFrame
        let overlap = frame.intersection(focused.accessibilityFrame)
        return !label.isEmpty && label == (focused.accessibilityLabel ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            && !overlap.isNull && frame.width > 1 && frame.height > 1
            && overlap.width * overlap.height >= frame.width * frame.height * 0.8
    }

    private func finish(_ succeeded: Bool) {
        guard let continuation else { return }
        self.continuation = nil
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        timeout?.cancel()
        timeout = nil
        target = nil
        isCurrent = nil
        continuation.resume(returning: succeeded)
    }
}
