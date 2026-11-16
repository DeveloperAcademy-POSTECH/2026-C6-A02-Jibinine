//
//  EPUBResourceServer.swift
//  BookPizza
//

import Foundation
import ReadiumShared
import UIKit
import WebKit

/// EPUB ZIP의 자원을 Readium으로 읽어 WebKit에 전달. 외부 웹/파일 접근은 허용하지 않음.
@MainActor
final class EPUBResourceServer: NSObject, WKURLSchemeHandler {
    static let scheme = "book-epub"
    private static let root = URL(string: "book-epub://publication/")!

    let publication: Publication
    var isFixedLayout: Bool { publication.metadata.layout == .fixed }
    private var links: [String: Link] = [:]
    private var tasks: [ObjectIdentifier: Task<Void, Never>] = [:]
    private var resourceCache = EPUBResourceDataCache(maximumBytes: 16 * 1024 * 1024)
    private var resourceReads: [String: Task<Data, Error>] = [:]
    // 같은 책의 WebView마다 별도 비영구 저장소를 생성하지 않는다.
    private let websiteDataStore = WKWebsiteDataStore.nonPersistent()
    private var paginationCounts: [String: Int] = [:]

    func setPaginationCounts(_ counts: [String: Int]) {
        guard counts.values.allSatisfy({ $0 > 0 && $0 <= Book.maximumEPUBPageCount }) else { return }
        paginationCounts = counts
    }

    init(publication: Publication) throws {
        self.publication = publication
        super.init()
        for link in publication.readingOrder + publication.resources {
            guard let url = Self.resourceURL(for: link.href) else { continue }
            links[url.path] = link
        }
        guard !links.isEmpty else { throw EPUBReadingError.noReadableContent }
    }

    func url(for link: Link) throws -> URL {
        guard let url = Self.resourceURL(for: link.href), links[url.path] != nil else {
            throw EPUBReadingError.unsupportedResource
        }
        return url
    }

    func fixedViewport(for link: Link) async throws -> CGSize {
        guard isFixedLayout, link.mediaType?.isHTML == true,
              let url = Self.resourceURL(for: link.href) else { throw EPUBReadingError.unsupportedResource }
        let data = try await resourceData(for: link, path: url.path)
        guard let html = String(data: data, encoding: .utf8) else { throw EPUBReadingError.unsupportedEncoding }
        guard let viewport = EPUBFixedPageLayout.viewport(in: html) else { throw EPUBReadingError.unsupportedLayout }
        return viewport
    }

    private static func resourceURL(for href: String) -> URL? {
        guard let relative = URL(string: href), relative.scheme == nil,
              let url = URL(string: href, relativeTo: root)?.absoluteURL.standardized,
              url.scheme == scheme, url.host == root.host,
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }
        components.query = nil
        components.fragment = nil
        return components.url
    }

    /// 책 내부의 파일만 읽는 WebView를 만든다. 본문 스크롤 대신 페이지 분할 코드로 이동한다.
    func makeWebView(layout: EPUBLayoutProfile, page: Link? = nil) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = websiteDataStore
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.setURLSchemeHandler(self, forURLScheme: Self.scheme)
        if !isFixedLayout {
            // 고정형에는 텍스트용 강제 서체·단 나눔·이미지 크기 제한을 적용하지 않는다.
            if let page, let count = paginationCounts[page.href] {
                configuration.userContentController.addUserScript(WKUserScript(
                    source: "window.__bpKnownPageCount = \(count);",
                    injectionTime: .atDocumentStart,
                    forMainFrameOnly: true,
                    in: .defaultClient
                ))
            }
            configuration.userContentController.addUserScript(WKUserScript(
                source: layout.installScript,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true,
                in: .defaultClient
            ))
        }

        do {
            let preservesCover = page?.href == publication.readingOrder.first?.href
            configuration.userContentController.addUserScript(WKUserScript(
                source: isFixedLayout
                    ? EPUBReadingAppearance.fixedLayoutInstallScript(preservesCover: preservesCover)
                    : EPUBReadingAppearance.installScript,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true,
                in: .defaultClient
            ))
        }

        let webView = WKWebView(frame: CGRect(origin: .zero, size: layout.pageSize),
                                configuration: configuration)
        webView.isOpaque = true
        webView.backgroundColor = EPUBReadingAppearance.background
        webView.scrollView.backgroundColor = EPUBReadingAppearance.background
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.bounces = false
        if isFixedLayout { webView.scrollView.contentInsetAdjustmentBehavior = .never }
        webView.isUserInteractionEnabled = false
        webView.allowsBackForwardNavigationGestures = false
        return webView
    }

    // book-epub:// 요청을 받으면 Readium에서 해당 HTML·CSS·이미지 데이터를 찾아 전달한다.
    // 이름은 Server지만 별도의 인터넷 서버를 띄우는 것은 아니다.
    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        let identifier = ObjectIdentifier(urlSchemeTask)
        tasks[identifier] = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                guard let url = urlSchemeTask.request.url,
                      url.scheme == Self.scheme, url.host == Self.root.host,
                      let link = self.links[url.standardized.path] else {
                    throw EPUBReadingError.unsupportedResource
                }
                let data = try await self.resourceData(for: link, path: url.standardized.path)
                try Task.checkCancellation()
                let isHTML = link.mediaType?.isHTML == true
                guard self.tasks[identifier] != nil else { return }
                // XHTML도 text/html로 파싱해 앱의 공통 페이지 컨테이너를 적용.
                let mime = isHTML ? "text/html" : (link.mediaType?.string ?? "application/octet-stream")
                let response = URLResponse(url: url, mimeType: mime,
                                           expectedContentLength: data.count,
                                           textEncodingName: isHTML ? "utf-8" : nil)
                urlSchemeTask.didReceive(response)
                urlSchemeTask.didReceive(data)
                urlSchemeTask.didFinish()
            } catch {
                guard !Task.isCancelled, self.tasks[identifier] != nil else { return }
                urlSchemeTask.didFailWithError(error)
            }
            self.tasks[identifier] = nil
        }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {
        let identifier = ObjectIdentifier(urlSchemeTask)
        tasks.removeValue(forKey: identifier)?.cancel()
    }

    /// 같은 문서의 여러 페이지에서 사용하는 자원을 재사용한다.
    /// 한 WebView 요청이 취소돼도 다른 페이지가 기다리는 공통 읽기는 취소하지 않는다.
    private func resourceData(for link: Link, path: String) async throws -> Data {
        if let data = resourceCache.value(for: path) {
            PerformanceSignpost.loadingEvent("EPUB.ResourceCacheHit")
            return data
        }
        if let task = resourceReads[path] { return try await task.value }
        guard let resource = publication.get(link) else { throw EPUBReadingError.unsupportedResource }
        let task = Task { @MainActor in
            try await PerformanceSignpost.measureLoading("EPUB.ResourceRead") {
                let data = try await resource.read().get()
                guard data.count <= 32 * 1024 * 1024 else { throw EPUBReadingError.resourceTooLarge }
                guard link.mediaType?.isHTML == true else { return data }
                guard let html = String(data: data, encoding: .utf8) else {
                    throw EPUBReadingError.unsupportedEncoding
                }
                return Data(Self.securedHTML(html).utf8)
            }
        }
        resourceReads[path] = task
        defer { resourceReads[path] = nil }
        let data = try await task.value
        resourceCache.insert(data, for: path)
        return data
    }

    private static func securedHTML(_ html: String) -> String {
        // EPUB의 스크립트, 원격 폰트/이미지, iframe, 폼 및 외부 연결 차단.
        let policy = "default-src 'none'; img-src book-epub: data:; style-src book-epub: 'unsafe-inline'; font-src book-epub: data:; media-src 'none'; connect-src 'none'; frame-src 'none'; object-src 'none'; base-uri 'none'; form-action 'none'"
        let meta = "<meta http-equiv=\"Content-Security-Policy\" content=\"\(policy)\"><meta charset=\"utf-8\">"
        if let head = html.range(of: "<head[^>]*>", options: [.regularExpression, .caseInsensitive]) {
            var secured = html
            secured.insert(contentsOf: meta, at: head.upperBound)
            return secured
        }
        return "<!doctype html><html><head>\(meta)</head><body>\(html)</body></html>"
    }
}

/// 압축 해제된 자원 데이터만 보관한다. WebView나 이미지 디코딩 결과는 보관하지 않는다.
/// 예산을 초과하면 가장 오래 사용하지 않은 데이터부터 제거한다.
nonisolated struct EPUBResourceDataCache {
    let maximumBytes: Int
    private var values: [String: Data] = [:]
    private var order: [String] = []
    private(set) var byteCount = 0

    mutating func value(for key: String) -> Data? {
        guard let value = values[key] else { return nil }
        order.removeAll { $0 == key }
        order.append(key)
        return value
    }

    mutating func insert(_ data: Data, for key: String) {
        guard data.count <= maximumBytes else { return }
        if let old = values.removeValue(forKey: key) { byteCount -= old.count }
        order.removeAll { $0 == key }
        while byteCount > maximumBytes - data.count, let oldest = order.first {
            order.removeFirst()
            if let removed = values.removeValue(forKey: oldest) { byteCount -= removed.count }
        }
        values[key] = data
        order.append(key)
        byteCount += data.count
    }
}
