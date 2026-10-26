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
              let resource = publication.get(link) else { throw EPUBReadingError.unsupportedResource }
        let data = try await resource.read().get()
        guard data.count <= 32 * 1024 * 1024 else { throw EPUBReadingError.resourceTooLarge }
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
    func makeWebView(layout: EPUBLayoutProfile) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.setURLSchemeHandler(self, forURLScheme: Self.scheme)
        if !isFixedLayout {
            // 고정형에는 텍스트용 강제 서체·단 나눔·이미지 크기 제한을 적용하지 않는다.
            configuration.userContentController.addUserScript(WKUserScript(
                source: layout.installScript,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true,
                in: .defaultClient
            ))
        }

        let webView = WKWebView(frame: CGRect(origin: .zero, size: layout.pageSize),
                                configuration: configuration)
        webView.isOpaque = true
        webView.backgroundColor = .white
        webView.scrollView.backgroundColor = .white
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
                      let link = self.links[url.standardized.path],
                      let resource = self.publication.get(link) else {
                    throw EPUBReadingError.unsupportedResource
                }
                var data = try await resource.read().get()
                try Task.checkCancellation()
                guard data.count <= 32 * 1024 * 1024 else {
                    throw EPUBReadingError.resourceTooLarge
                }
                let isHTML = link.mediaType?.isHTML == true
                if isHTML {
                    guard let html = String(data: data, encoding: .utf8) else {
                        throw EPUBReadingError.unsupportedEncoding
                    }
                    data = Data(Self.securedHTML(html).utf8)
                }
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
