//
//  EPUBHTMLPageController.swift
//  BookPizza
//

import UIKit
import ReadiumShared
import WebKit

/// WebKit 레이아웃은 항상 기준 크기. 화면 크기가 바뀔 때 본문을 재배치하지 않고 축소/확대만 함.
@MainActor
final class EPUBHTMLPageController: UIViewController, WKNavigationDelegate, ReadingPagePositioning, ReadingPageReadiness {
    var onPageReadinessChanged: ((Bool) -> Void)?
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
    private let spinner = UIActivityIndicatorView(style: .medium)
    private var initialPreparationTask: Task<Void, Never>?
    private var initialTaskID = UUID()
    private var didPrepareInitialPage = false
    private var lastLayoutSize: CGSize?
    private var fixedViewport: CGSize?
    private var voiceOverFocusTask: Task<Void, Never>?
    private var paragraphMemos: ReadingParagraphMemoCoordinator?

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
        if !server.isFixedLayout, page != nil, let annotations, let annotationPageKey {
            let coordinator = ReadingParagraphMemoCoordinator(owner: self, model: annotations,
                                                             pageKey: annotationPageKey, webView: webView)
            coordinator.onGroupingChanged = { [weak self] grouped in
                self?.annotationOverlay?.usesGroupedVoiceOverMemos = grouped
            }
            paragraphMemos = coordinator
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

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
        spinner.isAccessibilityElement = false
        loadingCover.addSubview(spinner)
        spinner.startAnimating()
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
        startInitialPreparationIfNeeded()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        startInitialPreparationIfNeeded()
        paragraphMemos?.setVisible(true)
    }

    private func startInitialPreparationIfNeeded() {
        // UIKit이 캐시에 미리 만든 화면 밖 페이지에서는 WebKit 프레임을 기다리지 않음.
        guard let (link, column) = initialPage,
              !didPrepareInitialPage, initialPreparationTask == nil else { return }
        let identifier = UUID()
        initialTaskID = identifier
        initialPreparationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                _ = try await self.prepare(link: link, column: column)
                try Task.checkCancellation()
                guard self.initialTaskID == identifier else { return }
                self.didPrepareInitialPage = true
            } catch is CancellationError {
            } catch {
                guard self.initialTaskID == identifier else { return }
                self.errorLabel.text = "페이지를 표시하지 못했어요."
                self.errorLabel.isHidden = false
            }
            if self.initialTaskID == identifier { self.initialPreparationTask = nil }
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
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
    func focusReadingStartForVoiceOver(announcement: String?, while isCurrent: @escaping @MainActor () -> Bool) {
        voiceOverFocusTask?.cancel()
        let identifier = requestID
        voiceOverFocusTask = Task { @MainActor [weak self] in
            // HTML 준비 직후에는 WebKit의 접근성 요소가 아직 생성되지 않았을 수 있다.
            for attempt in 0..<4 {
                await Task.yield()
                guard let self, !Task.isCancelled, self.requestID == identifier,
                      self.isPageReady, self.viewIfLoaded?.window != nil,
                      UIAccessibility.isVoiceOverRunning, isCurrent() else { return }
                self.view.layoutIfNeeded()
                if let first = self.firstVisibleReadingElement() {
                    ReadingVoiceOverFocus.post(to: first, announcement: announcement, while: isCurrent)
                    return
                }
                if attempt < 3 {
                    do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
                } else {
                    // 내부 요소를 얻지 못해도 사라진 로딩 위치가 아닌 본문으로 초점을 돌린다.
                    ReadingVoiceOverFocus.post(to: self.webView, announcement: announcement, while: isCurrent)
                }
            }
        }
    }

    /// 현재 페이지에 보이는 웹 본문 요소 중 위쪽·왼쪽에 있는 것을 찾는다.
    /// 화면 밖의 단, 툴바, 필기 레이어는 대상에 포함하지 않는다.
    private func firstVisibleReadingElement() -> NSObject? {
        let viewport = webView.accessibilityFrame.intersection(pageContainer.accessibilityFrame)
        guard !viewport.isNull, !viewport.isEmpty else { return nil }
        var visited = Set<ObjectIdentifier>()
        var candidates: [(element: NSObject, frame: CGRect)] = []
        func visit(_ element: NSObject, depth: Int) {
            guard depth < 32, visited.count < 2048,
                  visited.insert(ObjectIdentifier(element)).inserted,
                  !element.accessibilityElementsHidden else { return }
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
            // 내부 본문 요소를 얻었다면 이를 담은 컨테이너 자체를 선택하지 않는다.
            guard candidates.count == previousCount, element !== webView,
                  element.isAccessibilityElement,
                  !(element.accessibilityLabel ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            let frame = element.accessibilityFrame.intersection(viewport)
            guard !frame.isNull, frame.width > 1, frame.height > 1 else { return }
            candidates.append((element, frame))
        }
        visit(webView, depth: 0)
        return candidates.min {
            if abs($0.frame.minY - $1.frame.minY) > 2 { return $0.frame.minY < $1.frame.minY }
            return $0.frame.minX < $1.frame.minX
        }?.element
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
        spinner.center = CGPoint(x: size.width / 2, y: size.height / 2)
        errorLabel.frame = view.bounds.insetBy(dx: 24, dy: 24)
    }

    /// HTML과 폰트·이미지가 준비될 때까지 기다린다. 반환값은 이 HTML의 분할 페이지 수다.
    /// column이 있으면 해당 쪽을 표시하고, 없으면 전체 쪽수만 측정한다.
    func prepare(link: Link, column: Int? = nil) async throws -> Int {
        // 쪽수 측정용 HTML과 실제 표시할 페이지의 준비 시간을 구분한다.
        if column == nil {
            return try await PerformanceSignpost.measureLoading("EPUB.MeasureHTML") {
                try await prepareContent(link: link, column: column)
            }
        }
        return try await PerformanceSignpost.measureLoading("EPUB.PageReady") {
            try await prepareContent(link: link, column: column)
        }
    }

    private func prepareContent(link: Link, column: Int?) async throws -> Int {
        guard !server.isFixedLayout || column == nil || column == 0 else {
            throw EPUBReadingError.invalidPagination
        }
        cancelPreparation()
        loadViewIfNeeded()
        isPageReady = false
        pageContainer.accessibilityElementsHidden = true
        let url = try server.url(for: link)
        let identifier = UUID()
        requestID = identifier
        self.column = column
        errorLabel.isHidden = true
        // WebKit을 숨기지 않고 흰 덮개를 올려 레이아웃 계산은 계속 실행되게 함.
        loadingCover.isHidden = false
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
        // JS 내부의 실제 소요 시간을 같은 응답에 담아 추가 WebKit 왕복 없이 기록한다.
        let script = """
        const count = await (async () => { \(pageScript) })();
        return { count, timings: window.__bpLayout.timings };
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
                    let detail = ["stylesMs", "fontsMs", "imagesMs", "framesMs", "scanMs", "scanCalls", "reusedCount"].map {
                        "\($0)=\((timings[$0] as? NSNumber)?.doubleValue ?? 0)"
                    }.joined(separator: " ")
                    PerformanceSignpost.loadingEvent("EPUB.HTMLTimings", detail: detail)
                }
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
        guard UIAccessibility.isVoiceOverRunning, initialPage != nil else {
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
        return text.length > 0 && /^[\s\uFFFD\u25A0\u25A1\u25A2\u25A3\u25AF\u2588]+$/u.test(text);
    }
    // 문장과 섞인 기호나 명시적인 접근성 이름이 있는 요소는 건드리지 않는다.
    for (const element of document.querySelectorAll("p, span, div, h1, h2, h3, h4, h5, h6, li, figcaption")) {
        if (element.children.length || element.hasAttribute("aria-label") || element.hasAttribute("aria-labelledby")) continue;
        if (element.hasAttribute("role") || element.hasAttribute("tabindex") ||
            element.closest("a, button, input, textarea, select, [contenteditable='true']")) continue;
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
        isPageReady = false
        if continuation != nil { finish(.failure(EPUBReadingError.renderingStopped)) }
        else {
            errorLabel.text = "페이지를 다시 열어 주세요."
            errorLabel.isHidden = false
        }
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
    static func post(to element: Any, announcement: String?, while isCurrent: @escaping @MainActor () -> Bool) {
        guard UIAccessibility.isVoiceOverRunning, isCurrent() else { return }
        UIAccessibility.post(notification: .screenChanged, argument: element)
        guard let announcement else { return }
        // 본문 초점을 바꾸지 않고, 현재 발화를 끊지 않는 안내를 한 번 추가한다.
        DispatchQueue.main.async {
            guard UIAccessibility.isVoiceOverRunning, isCurrent() else { return }
            let message = NSAttributedString(string: announcement, attributes: [
                .accessibilitySpeechQueueAnnouncement: NSNumber(value: true)
            ])
            UIAccessibility.post(notification: .announcement, argument: message)
        }
    }
}
