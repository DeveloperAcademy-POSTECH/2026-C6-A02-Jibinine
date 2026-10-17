//
//  EPUBHTMLPageController.swift
//  BookPizza
//

import UIKit
import ReadiumShared
import WebKit

/// WebKit 레이아웃은 항상 기준 크기. 화면 크기가 바뀔 때 본문을 재배치하지 않고 축소/확대만 함.
@MainActor
final class EPUBHTMLPageController: UIViewController, WKNavigationDelegate {
    private let server: EPUBResourceServer
    private let layout: EPUBLayoutProfile
    private let webView: WKWebView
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

    init(server: EPUBResourceServer, layout: EPUBLayoutProfile, page: (Link, Int)? = nil,
         annotations: ReadingAnnotationsViewModel? = nil, annotationPageKey: String? = nil) {
        self.server = server
        self.layout = layout
        initialPage = page
        webView = server.makeWebView(layout: layout)
        if let annotations, let annotationPageKey {
            annotationOverlay = AnnotationOverlayView(model: annotations, pageKey: annotationPageKey)
        } else { annotationOverlay = nil }
        super.init(nibName: nil, bundle: nil)
        webView.navigationDelegate = self
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() {
        let container = UIView()
        container.backgroundColor = .white
        container.clipsToBounds = true
        pageContainer.clipsToBounds = true
        pageContainer.addSubview(webView)
        if let annotationOverlay { pageContainer.addSubview(annotationOverlay) }
        container.addSubview(pageContainer)
        loadingCover.backgroundColor = .white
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
                self.errorLabel.text = "이 페이지를 표시할 수 없어요.\n\(error.localizedDescription)"
                self.errorLabel.isHidden = false
            }
            if self.initialTaskID == identifier { self.initialPreparationTask = nil }
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        guard initialPage != nil else { return }
        initialTaskID = UUID()
        initialPreparationTask?.cancel()
        initialPreparationTask = nil
        if !didPrepareInitialPage { cancelPreparation() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let size = view.bounds.size
        guard size.width > 0, size.height > 0 else { return }
        // 입력/포커스 갱신만으로 같은 책의 기준 프레임과 배율을 다시 설정하지 않는다.
        guard size != lastLayoutSize else { return }
        lastLayoutSize = size
        let scale = min(size.width / layout.width, size.height / layout.height)
        // 본문과 메모를 같은 좌표계에서 한 번에 변환한다.
        pageContainer.bounds = CGRect(origin: .zero, size: layout.pageSize)
        pageContainer.center = CGPoint(x: size.width / 2, y: size.height / 2)
        pageContainer.transform = CGAffineTransform(scaleX: scale, y: scale)
        webView.frame = pageContainer.bounds
        annotationOverlay?.frame = pageContainer.bounds
        loadingCover.frame = view.bounds
        spinner.center = CGPoint(x: size.width / 2, y: size.height / 2)
        errorLabel.frame = view.bounds.insetBy(dx: 24, dy: 24)
    }

    func prepare(link: Link, column: Int? = nil) async throws -> Int {
        cancelPreparation()
        loadViewIfNeeded()
        let url = try server.url(for: link)
        let identifier = UUID()
        requestID = identifier
        self.column = column
        errorLabel.isHidden = true
        // WebKit을 숨기지 않고 흰 덮개를 올려 레이아웃 계산은 계속 실행되게 함.
        loadingCover.isHidden = false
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

    func cancelPreparation() {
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
        if case .success = result { loadingCover.isHidden = true }
        pending.resume(with: result)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard continuation != nil, navigation === activeNavigation else { return }
        let identifier = requestID
        let script = column.map { layout.pageScript(column: $0) } ?? EPUBLayoutProfile.measureScript
        webView.callAsyncJavaScript(script, arguments: [:], in: nil, in: .defaultClient) {
            [weak self] result in
            guard let self, self.requestID == identifier, self.continuation != nil else { return }
            switch result {
            case .success(let value):
                guard let number = value as? NSNumber,
                      number.intValue > 0, number.intValue <= 5000 else {
                    self.finish(.failure(EPUBReadingError.invalidPagination))
                    return
                }
                self.finish(.success(number.intValue))
            case .failure(let error):
                self.finish(.failure(error))
            }
        }
    }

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
        if continuation != nil { finish(.failure(EPUBReadingError.renderingStopped)) }
        else {
            errorLabel.text = "페이지 표시가 중단됐어요. 다른 페이지로 이동한 뒤 다시 열어 주세요."
            errorLabel.isHidden = false
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        // 링크 탭/팝업은 MVP에서 비활성화. 본문 안의 외부 페이지로 벗어나지 않음.
        let isLocal = navigationAction.request.url?.scheme == EPUBResourceServer.scheme
        decisionHandler(isLocal && navigationAction.navigationType == .other ? .allow : .cancel)
    }
}
