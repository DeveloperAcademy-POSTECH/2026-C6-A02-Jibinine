import Combine
import SwiftUI
import UIKit
import WebKit

/// 본문 문단의 안내 버튼과 기존 메모 모델·목록을 연결한다. 페이지마다 하나씩 소유한다.
@MainActor
final class ReadingParagraphMemoCoordinator: NSObject, WKScriptMessageHandler, UIAdaptivePresentationControllerDelegate {
    private var voiceOver: VoiceOverLocalization {
        VoiceOverLocalization(isVoiceOverEnabled: UIAccessibility.isVoiceOverRunning)
    }
    var onGroupingChanged: ((Bool) -> Void)?
    var onPageSummaryChanged: ((String?) -> Void)?
    var onRestorePageSummary: (() -> Void)?
    var onReadingElementsChanged: (([ReadingPageAccessibilityElement]?) -> Void)?
    private(set) var readingElements: [ReadingPageAccessibilityElement] = []
    private(set) var hasReadingSnapshot = false

    private weak var owner: UIViewController?
    private weak var webView: WKWebView?
    private weak var readingContainer: UIView?
    private var readingElementCache: [String: ReadingPageAccessibilityElement] = [:]
    private var paragraphOrder: [String] = []
    private let model: ReadingAnnotationsViewModel
    private let pageKey: String
    private var observations: Set<AnyCancellable> = []
    private var isReady = false
    private var isVisible = false
    private var appliedItems: [ReadingParagraphMemo]?
    private var groups: [String: [String]] = [:]
    private var pendingItems: [ReadingParagraphMemo]?
    private var refreshTask: Task<Void, Never>?
    private var refreshID = UUID()
    private var restoreTask: Task<Void, Never>?
    private var restoreID = UUID()
    private var listController: UIViewController?
    private var openedGroup: String?
    private var pendingReturnGroup: String?

    init(owner: UIViewController, model: ReadingAnnotationsViewModel, pageKey: String, webView: WKWebView? = nil,
         readingContainer: UIView? = nil) {
        self.owner = owner
        self.model = model
        self.pageKey = pageKey
        self.webView = webView
        self.readingContainer = readingContainer
        super.init()
        if let webView {
            webView.configuration.userContentController.add(
                WeakParagraphMemoHandler(self), contentWorld: .defaultClient, name: "readingParagraphMemos"
            )
        }
        model.objectWillChange.sink { [weak self] in
            DispatchQueue.main.async { [weak self] in self?.refresh() }
        }.store(in: &observations)
        NotificationCenter.default.publisher(for: UIAccessibility.voiceOverStatusDidChangeNotification)
            .receive(on: DispatchQueue.main).sink { [weak self] _ in
                self?.appliedItems = nil
                self?.refresh()
            }.store(in: &observations)
    }

    // WebKit를 다시 열면 문단의 DOM·접근성 요소도 새로 만든다. 이전 비동기 결과는 버린다.
    func pageWillReload() {
        isReady = false
        refreshID = UUID()
        refreshTask?.cancel()
        refreshTask = nil
        pendingItems = nil
        appliedItems = nil
        groups = [:]
        readingElementCache = [:]
        paragraphOrder = []
        readingElements = []
        hasReadingSnapshot = false
        restoreID = UUID()
        restoreTask?.cancel()
        restoreTask = nil
        onGroupingChanged?(false)
        onReadingElementsChanged?(nil)
    }

    func pageReady() { isReady = true; refresh() }

    func setVisible(_ visible: Bool) {
        isVisible = visible
        if visible { refresh() }
        else { restoreID = UUID(); restoreTask?.cancel(); restoreTask = nil }
    }

    func openPageSummary() { open(groupID: "page") }

    private func refresh() {
        if isReady, let pendingReturnGroup, model.discussions?.selectedID == nil, listController == nil {
            restoreFocus(to: pendingReturnGroup)
        }
        guard isReady, isVisible, UIAccessibility.isVoiceOverRunning else {
            onGroupingChanged?(false)
            onPageSummaryChanged?(nil)
            onReadingElementsChanged?(nil)
            webView?.isUserInteractionEnabled = false
            return
        }
        let items = ReadingParagraphMemoSource.items(model: model, pageKey: pageKey)
        guard let webView else {
            groups = items.isEmpty ? [:] : ["page": items.map(\.id)]
            onPageSummaryChanged?(items.isEmpty ? nil : voiceOver("reading.memo.page.count", "이 페이지에 메모 \(items.count)개가 있습니다."))
            onGroupingChanged?(!items.isEmpty)
            return
        }
        webView.isUserInteractionEnabled = true
        guard appliedItems != items else {
            onGroupingChanged?(!groups.isEmpty)
            onReadingElementsChanged?(readingElements.isEmpty ? nil : readingElements)
            return
        }
        pendingItems = items
        guard refreshTask == nil else { return }
        let identifier = refreshID
        refreshTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { if self.refreshID == identifier { self.refreshTask = nil } }
            while let snapshot = self.pendingItems {
                self.pendingItems = nil
                guard !Task.isCancelled, self.refreshID == identifier, self.isReady,
                      self.isVisible, UIAccessibility.isVoiceOverRunning else { return }
                let points = snapshot.map { ["id": $0.id, "x": $0.x, "y": $0.y] as [String: Any] }
                do {
                    // 같은 왕복에서 현재 쪽의 문단과 메모 순서를 함께 받는다.
                    let script = """
                    const groups = (() => { \(ReadingParagraphMemoScript.update) })();
                    const reading = (() => { \(ReadingPageVoiceOverScript.snapshot) })();
                    return { groups, reading };
                    """
                    // 번역 문구는 JavaScript 소스에 끼워 넣지 않고 인자로 전달한다.
                    let countToken = "{memo-count}"
                    let labels = [
                        "countToken": countToken,
                        "page": voiceOver("reading.memo.page.summary", "이 페이지에 메모 \(countToken)개가 있습니다. 두 번 탭하면 메모를 확인합니다."),
                        "paragraph": voiceOver("reading.memo.paragraph.summary", "이 문단 주변에 메모 \(countToken)개가 있습니다. 두 번 탭하면 메모를 확인합니다.")
                    ]
                    let value = try await Self.runScript(script, arguments: ["memos": points, "memoLabels": labels], in: webView)
                    guard !Task.isCancelled, self.refreshID == identifier, self.isReady,
                      self.isVisible, UIAccessibility.isVoiceOverRunning else { return }
                    if self.pendingItems != nil { continue }
                    let allowed = Set(snapshot.map(\.id))
                    var nextGroups: [String: [String]] = [:]
                    let response = value as? [String: Any] ?? [:]
                    for row in response["groups"] as? [[String: Any]] ?? [] {
                        guard let id = row["id"] as? String, id.hasPrefix("bp-memos-"),
                              let ids = row["memoIDs"] as? [String] else { continue }
                        let valid = ids.filter { allowed.contains($0) }
                        if !valid.isEmpty { nextGroups[id] = valid }
                    }
                    self.groups = nextGroups
                    self.appliedItems = snapshot
                    self.onGroupingChanged?(!nextGroups.isEmpty)
                    self.updateReadingElements(response["reading"] as? [[String: Any]] ?? [])
                } catch {
                    guard !Task.isCancelled, self.refreshID == identifier, self.isReady else { return }
                    // 실패했을 때 장 전체 WebView를 다시 노출하면 화면 밖 본문으로 이동하므로 쪽 안의 오류만 제공한다.
                    self.onGroupingChanged?(false)
                    self.updateReadingElements([["id": "bp-reading-error", "kind": "paragraph",
                        "text": voiceOver("reading.page.readFailed", "이 페이지의 본문을 읽어오지 못했어요."),
                        "rect": ["x": 24, "y": 24, "width": 400, "height": 44]]])
                }
            }
        }
    }

    private func updateReadingElements(_ rows: [[String: Any]]) {
        hasReadingSnapshot = true
        guard let readingContainer else { return }
        var next: [ReadingPageAccessibilityElement] = []
        var nextParagraphs: [String] = []
        for row in rows {
            guard let id = row["id"] as? String, let kind = row["kind"] as? String,
                  let text = row["text"] as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let rect = row["rect"] as? [String: NSNumber] else { continue }
            let frame = CGRect(x: rect["x"]?.doubleValue ?? 0, y: rect["y"]?.doubleValue ?? 0,
                               width: rect["width"]?.doubleValue ?? 0, height: rect["height"]?.doubleValue ?? 0)
            guard frame.width > 0, frame.height > 0 else { continue }
            let element = readingElementCache[id] ?? ReadingPageAccessibilityElement(id: id, kind: kind, container: readingContainer)
            element.readingText = text
            element.resumeText = row["resumeText"] as? String
            element.continuesFromPreviousPage = row["continuesFromPreviousPage"] as? Bool ?? false
            element.accessibilityFrameInContainerSpace = frame
            if kind == "summary", let groupID = row["groupID"] as? String {
                element.onActivate = { [weak self] in
                    guard let self, self.groups[groupID]?.isEmpty == false else { return false }
                    self.open(groupID: groupID)
                    return true
                }
            } else {
                element.onActivate = nil
                if kind == "paragraph" || kind == "heading" || kind == "link" { nextParagraphs.append(id) }
            }
            readingElementCache[id] = element
            next.append(element)
        }
        if next.isEmpty {
            let empty = readingElementCache["bp-reading-empty"]
                ?? ReadingPageAccessibilityElement(id: "bp-reading-empty", kind: "paragraph", container: readingContainer)
            empty.readingText = voiceOver("reading.page.empty", "빈 페이지")
            empty.accessibilityFrameInContainerSpace = CGRect(x: 24, y: 24, width: 240, height: 44)
            next.append(empty)
            readingElementCache[empty.readingID] = empty
        }
        readingElements = next
        paragraphOrder = nextParagraphs
        // 항목의 식별성과 객체를 유지해야 메모 갱신만으로 현재 읽던 문단의 초점이 사라지지 않는다.
        let retained = Set(next.map(\.readingID))
        readingElementCache = readingElementCache.filter { retained.contains($0.key) }
        onReadingElementsChanged?(next.isEmpty ? nil : next)
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.webView === webView, message.frameInfo.isMainFrame,
              let body = message.body as? [String: Any], let id = body["id"] as? String else { return }
        open(groupID: id)
    }

    private func open(groupID: String) {
        guard UIAccessibility.isVoiceOverRunning, isVisible, listController == nil,
              let ids = groups[groupID], !ids.isEmpty, let owner, owner.viewIfLoaded?.window != nil,
              !Self.hasPresentedController(above: owner) else { return }
        model.finishEditing()
        model.discussions?.close()
        navigationHandler?.readingMemosDidOpen()
        let presentation = ReadingParagraphMemoPresentation()
        let content = ReadingParagraphMemoList(model: model, presentation: presentation, pageKey: pageKey, memoIDs: ids,
            onClose: { [weak self] in self?.closeList() },
            onOpenDiscussion: { [weak self] id in self?.closeList(openingDiscussion: id) })
        let host = UIHostingController(rootView: content)
        restoreID = UUID()
        restoreTask?.cancel()
        restoreTask = nil
        pendingReturnGroup = nil
        host.modalPresentationStyle = .pageSheet
        host.view.accessibilityViewIsModal = true
        host.sheetPresentationController?.detents = [.medium(), .large()]
        listController = host
        openedGroup = groupID
        owner.present(host, animated: true) { [weak self, weak host] in
            guard let self, let host, self.listController === host else { return }
            presentation.isPresented = true
        }
        host.presentationController?.delegate = self
    }

    private func closeList(openingDiscussion: String? = nil) {
        guard let host = listController, !host.isBeingDismissed else { return }
        host.dismiss(animated: true) { [weak self, weak host] in
            guard let self, self.listController === host else { return }
            self.didCloseList(openingDiscussion: openingDiscussion)
        }
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        guard presentationController.presentedViewController === listController else { return }
        didCloseList(openingDiscussion: nil)
    }

    private func didCloseList(openingDiscussion: String?) {
        listController = nil
        model.stopAudio()
        pendingReturnGroup = openedGroup
        openedGroup = nil
        if let id = openingDiscussion,
           model.discussions?.visibleDiscussions.contains(where: { $0.id == id }) == true {
            model.setTool(.read)
            model.selectDiscussion(id)
        }
        if model.discussions?.selectedID == nil, let pendingReturnGroup { restoreFocus(to: pendingReturnGroup) }
    }

    private func restoreFocus(to groupID: String) {
        guard restoreTask == nil, isVisible, UIAccessibility.isVoiceOverRunning else { return }
        let identifier = UUID()
        restoreID = identifier
        restoreTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { if self.restoreID == identifier { self.restoreTask = nil } }
            // 시트가 사라지기 전에 본문으로 초점을 빼앗지 않는다.
            for _ in 0..<12 {
                guard !Task.isCancelled, self.restoreID == identifier, self.pendingReturnGroup == groupID,
                      self.isVisible, UIAccessibility.isVoiceOverRunning,
                      self.model.discussions?.selectedID == nil, let owner = self.owner,
                      owner.viewIfLoaded?.window != nil else { return }
                if !Self.hasPresentedController(above: owner) { break }
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
            }
            guard let owner = self.owner, !Self.hasPresentedController(above: owner) else { return }
            if !self.readingElements.isEmpty {
                // 네이티브 문단 목록을 쓰는 페이지는 숨겨진 WebView의 접근성 트리를 다시 찾지 않는다.
                for _ in 0..<30 {
                    guard !Task.isCancelled, self.restoreID == identifier, self.pendingReturnGroup == groupID,
                          self.isVisible, UIAccessibility.isVoiceOverRunning,
                          self.model.discussions?.selectedID == nil else { return }
                    if let index = self.paragraphOrder.firstIndex(of: groupID), index + 1 < self.paragraphOrder.count,
                       let target = self.readingElementCache[self.paragraphOrder[index + 1]] {
                        UIAccessibility.post(notification: .layoutChanged, argument: target)
                        break
                    }
                    if self.continueAfterPage() { break }
                    do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
                }
                self.pendingReturnGroup = nil
                return
            }
            if let webView = self.webView {
                // 접근성 트리가 복원될 때까지 기다리되, nil 초점 알림으로 첫 문단을 선택하지 않는다.
                for _ in 0..<30 {
                    guard !Task.isCancelled, self.restoreID == identifier,
                          self.pendingReturnGroup == groupID, self.isVisible,
                          UIAccessibility.isVoiceOverRunning, self.model.discussions?.selectedID == nil else { return }
                    do {
                        let value = try await Self.runScript(
                            ReadingParagraphMemoScript.focusNextParagraph, arguments: ["groupID": groupID], in: webView
                        )
                        guard !Task.isCancelled, self.restoreID == identifier,
                              self.pendingReturnGroup == groupID, self.isVisible else { return }
                        if let row = value as? [String: Any] {
                            if row["kind"] as? String == "pageEnd" {
                                if self.continueAfterPage() { break }
                            } else if let text = row["text"] as? String,
                                      let values = row["rects"] as? [[String: NSNumber]] {
                                let frames = values.map { value in
                                    UIAccessibility.convertToScreenCoordinates(CGRect(
                                        x: value["x"]?.doubleValue ?? 0, y: value["y"]?.doubleValue ?? 0,
                                        width: value["width"]?.doubleValue ?? 0, height: value["height"]?.doubleValue ?? 0
                                    ), in: webView)
                                }
                                if let target = self.readingElement(in: webView, text: text, frames: frames) {
                                    if !target.accessibilityElementIsFocused() {
                                        UIAccessibility.post(notification: .layoutChanged, argument: target)
                                    }
                                    break
                                }
                            }
                        }
                    } catch { }
                    do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
                }
            } else if !self.continueAfterPage() {
                self.onRestorePageSummary?()
            }
            self.pendingReturnGroup = nil
        }
    }

    private var navigationHandler: (any ReadingVoiceOverMemoNavigation)? {
        var ancestor = owner?.parent
        while let current = ancestor {
            if let handler = current as? any ReadingVoiceOverMemoNavigation { return handler }
            ancestor = current.parent
        }
        return nil
    }

    private func continueAfterPage() -> Bool {
        guard let owner, let navigationHandler else { return false }
        switch navigationHandler.continuationAfterMemos(from: owner) {
        case .content(let view):
            guard let target = ReadingVoiceOverFocus.firstReadingElement(in: view, viewport: view.accessibilityFrame) else {
                return false
            }
            if !target.accessibilityElementIsFocused() {
                UIAccessibility.post(notification: .layoutChanged, argument: target)
            }
            return true
        case .waiting: return false
        case .pageEnd:
            navigationHandler.focusPageNavigationAfterMemos()
            return true
        }
    }

    private static func hasPresentedController(above owner: UIViewController) -> Bool {
        var controller: UIViewController? = owner
        while let current = controller {
            if current.presentedViewController != nil { return true }
            controller = current.parent
        }
        return false
    }

    private static func runScript(_ script: String, arguments: [String: Any], in webView: WKWebView) async throws -> Any? {
        try await withCheckedThrowingContinuation { continuation in
            webView.callAsyncJavaScript(script, arguments: arguments, in: nil, in: .defaultClient) { result in
                continuation.resume(with: result.map { Optional($0) })
            }
        }
    }

    private func readingElement(in root: NSObject, text: String, frames: [CGRect]) -> NSObject? {
        func normalized(_ value: String) -> String {
            value.replacingOccurrences(of: "\u{00AD}", with: "")
                .replacingOccurrences(of: "\u{200B}", with: "")
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        let expected = normalized(text)
        guard !expected.isEmpty, !frames.isEmpty else { return nil }
        var visited = Set<ObjectIdentifier>()
        var matches: [(NSObject, CGFloat)] = []
        func visit(_ element: NSObject, depth: Int) {
            guard depth < 32, visited.count < 2048,
                  visited.insert(ObjectIdentifier(element)).inserted, !element.accessibilityElementsHidden else { return }
            if let view = element as? UIView, view.isHidden || view.alpha <= 0.01 { return }
            let traits = element.accessibilityTraits
            let isReadingContent = traits.contains(.staticText) || traits.contains(.header) || traits.contains(.link)
            if element !== root, element.isAccessibilityElement, isReadingContent, !traits.contains(.button),
               let label = element.accessibilityLabel.map(normalized), !label.isEmpty, expected.contains(label) {
                let frame = element.accessibilityFrame
                if frames.contains(where: { $0.intersection(frame).width > 1 && $0.intersection(frame).height > 1 }) {
                    matches.append((element, frame.minY * 10_000 + frame.minX))
                }
            }
            var children = (element.accessibilityElements ?? []).compactMap { $0 as? NSObject }
            if children.isEmpty {
                let count = element.accessibilityElementCount()
                if count > 0, count != NSNotFound {
                    children = (0..<min(count, 512)).compactMap { element.accessibilityElement(at: $0) as? NSObject }
                }
            }
            if children.isEmpty, let view = element as? UIView { children = view.subviews }
            for child in children { visit(child, depth: depth + 1) }
        }
        visit(root, depth: 0)
        return matches.min { $0.1 < $1.1 }?.0
    }
}

@MainActor
private final class WeakParagraphMemoHandler: NSObject, WKScriptMessageHandler {
    private weak var owner: ReadingParagraphMemoCoordinator?
    init(_ owner: ReadingParagraphMemoCoordinator) { self.owner = owner }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        owner?.userContentController(userContentController, didReceive: message)
    }
}

/// 현재 쪽의 본문·메모 안내를 VoiceOver에 전달하는 요소. 화면에 별도 UI를 그리지는 않는다.
@MainActor
final class ReadingPageAccessibilityElement: UIAccessibilityElement {
    let readingID: String
    let kind: String
    var resumeText: String?
    var continuesFromPreviousPage = false
    var onActivate: (() -> Bool)?
    var onFocus: (() -> Void)?
    var onBlur: (() -> Void)?

    /// 원래 읽을 내용. 이어읽기 중 메모 목록이 갱신돼도 현재 낭독 중인 이름은 바꾸지 않는다.
    var readingText = "" {
        didSet {
            if !isUsingResumeText { accessibilityLabel = readingText }
        }
    }

    private var isUsingResumeText = false

    init(id: String, kind: String, container: Any) {
        readingID = id
        self.kind = kind
        super.init(accessibilityContainer: container)
        isAccessibilityElement = true
        switch kind {
        case "heading":
            accessibilityTraits = [.header, .staticText]
        case "image":
            accessibilityTraits = .image
        case "link":
            accessibilityTraits = .link
        case "summary", "pageBoundary":
            accessibilityTraits = .button
        default:
            accessibilityTraits = .staticText
        }
    }

    /// 이번 초점에서만 이어읽기용 문구를 사용한다. 다음 탐색에서는 원래 본문으로 돌아간다.
    func useResumeTextOnce() {
        guard !isUsingResumeText, let resumeText,
              !resumeText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        isUsingResumeText = true
        accessibilityLabel = resumeText
    }

    override func accessibilityActivate() -> Bool {
        if let onActivate { return onActivate() }
        return super.accessibilityActivate()
    }

    override func accessibilityElementDidBecomeFocused() {
        super.accessibilityElementDidBecomeFocused()
        onFocus?()
    }

    override func accessibilityElementDidLoseFocus() {
        super.accessibilityElementDidLoseFocus()
        if isUsingResumeText {
            isUsingResumeText = false
            // 과거 이름을 별도로 저장하지 않고, 갱신된 최신 본문을 복구한다.
            accessibilityLabel = readingText
        }
        onBlur?()
    }
}

/// 시각적 EPUB과 별개로, 현재 쪽의 본문과 문단별 메모를 읽을 접근성 스냅샷을 만든다.
nonisolated enum ReadingPageVoiceOverScript {
    static let snapshot = #"""
    return (() => {
        const flow = document.getElementById("bp-flow");
        const viewport = document.getElementById("bp-viewport");
        const memoState = window.__bpParagraphMemos;
        if (!flow || !viewport || !memoState) return [];
        const bounds = viewport.getBoundingClientRect();
        const column = window.__bpLayout?.column ?? memoState.column;
        if (memoState.column !== column || bounds.width <= 0 || bounds.height <= 0) return [];
        const paragraphs = memoState.paragraphs || [];
        const normalize = value => String(value || "").replace(/\r\n?/g, "\n")
            .replace(/[^\S\n]+/gu, " ").replace(/ *\n */g, "\n").replace(/\n{3,}/g, "\n\n").trim();
        const decorationOnly = value => /^[\s\uFFFD\uFFFC\u25A0\u25A1\u25A2\u25A3\u25AF\u2588\u{1F650}-\u{1F67F}]+$/u.test(value);
        const clip = rect => {
            const left = Math.max(rect.left, bounds.left), top = Math.max(rect.top, bounds.top);
            const right = Math.min(rect.right, bounds.right), bottom = Math.min(rect.bottom, bounds.bottom);
            return right - left > 0.1 && bottom - top > 0.1
                ? { x: left, y: top, width: right - left, height: bottom - top } : null;
        };
        const union = rects => {
            if (!rects.length) return null;
            const x = Math.min(...rects.map(rect => rect.x)), y = Math.min(...rects.map(rect => rect.y));
            return { x, y, width: Math.max(...rects.map(rect => rect.x + rect.width)) - x,
                height: Math.max(...rects.map(rect => rect.y + rect.height)) - y };
        };
        const styles = new WeakMap();
        const styleOf = element => {
            if (!styles.has(element)) styles.set(element, getComputedStyle(element));
            return styles.get(element);
        };
        const excluded = element => {
            if (!element || element.closest('[aria-hidden="true"], [hidden], script, style, noscript, template, button, input, textarea, select, [contenteditable="true"], [data-bp-memo-summary]')) return true;
            if (styleOf(element).visibility === "hidden" || styleOf(element).visibility === "collapse") return true;
            for (let parent = element; parent; parent = parent.parentElement) {
                const style = styleOf(parent);
                if (style.display === "none" || style.contentVisibility === "hidden") return true;
                if (parent === flow) break;
            }
            return false;
        };
        const labels = element => {
            const direct = normalize(element.getAttribute("aria-label"));
            if (direct) return direct;
            return normalize((element.getAttribute("aria-labelledby") || "").split(/\s+/u)
                .map(id => document.getElementById(id)?.textContent || "").join(" "));
        };
        const order = (first, second) => {
            if (first.node === second.node) return 0;
            const position = first.node.compareDocumentPosition(second.node);
            if (position & 4) return -1;
            if (position & 2) return 1;
            return first.sequence - second.sequence;
        };
        let cache = window.__bpReadingAccessibility;
        if (!cache || cache.column !== column || cache.flow !== flow ||
            cache.width !== bounds.width || cache.height !== bounds.height) {
            const entries = [];
            const covered = new Set();
            const visibleParagraphs = new Set(paragraphs.filter(paragraph => !paragraph.fallback).map(paragraph => paragraph.element));
            const hasFallback = paragraphs.some(paragraph => paragraph.fallback);
            const semanticSelector = "p, h1, h2, h3, h4, h5, h6, li, blockquote";
            const leafParagraphs = new WeakMap();
            const offPageParagraph = element => {
                if (hasFallback) return false;
                const paragraph = element?.closest(semanticSelector);
                if (!paragraph || visibleParagraphs.has(paragraph)) return false;
                // 메모 목록은 중첩 문단이 있는 컨테이너를 제외한다. 그 안의 직접 텍스트는 화면 밖으로 단정하지 않는다.
                if (!leafParagraphs.has(paragraph)) leafParagraphs.set(paragraph, !paragraph.querySelector(semanticSelector));
                return leafParagraphs.get(paragraph);
            };
            let sequence = 0;
            const segmenter = typeof Intl.Segmenter === "function"
                ? new Intl.Segmenter(undefined, { granularity: "grapheme" }) : null;
            const offsetsFor = text => {
                const offsets = [0];
                if (segmenter) {
                    for (const part of segmenter.segment(text)) offsets.push(part.index + part.segment.length);
                } else {
                    let offset = 0;
                    for (const codePoint of text) { offset += codePoint.length; offsets.push(offset); }
                }
                return offsets;
            };
            const offsetsInColumn = node => {
                const text = node.data || "";
                if (!text.length) return null;
                const range = document.createRange();
                range.selectNodeContents(node);
                const allRects = Array.from(range.getClientRects());
                const rects = allRects.map(clip).filter(Boolean);
                if (!rects.length) return null;
                if (allRects.length && allRects.every(rect => rect.left >= bounds.left && rect.right <= bounds.right &&
                    rect.top >= bounds.top && rect.bottom <= bounds.bottom)) {
                    return { start: 0, end: text.length, rects };
                }
                const offsets = offsetsFor(text), last = offsets.length - 1;
                const intersects = (start, end) => {
                    if (start >= end) return false;
                    range.setStart(node, start); range.setEnd(node, end);
                    return Array.from(range.getClientRects()).some(rect => clip(rect) !== null);
                };
                // Prefix/suffix의 교차는 단조롭다. 글자마다 배치 위치를 전부 검사하지 않는다.
                let low = 1, high = last;
                while (low < high) {
                    const middle = Math.floor((low + high) / 2);
                    if (intersects(0, offsets[middle])) high = middle; else low = middle + 1;
                }
                const start = offsets[Math.max(0, low - 1)];
                low = 0; high = last - 1;
                while (low < high) {
                    const middle = Math.ceil((low + high) / 2);
                    if (intersects(offsets[middle], text.length)) low = middle; else high = middle - 1;
                }
                return { start, end: offsets[Math.min(last, low + 1)], rects };
            };
            const chunksIn = element => {
                const chunks = [];
                const walker = document.createTreeWalker(element, NodeFilter.SHOW_TEXT | NodeFilter.SHOW_ELEMENT);
                let node;
                while ((node = walker.nextNode())) {
                    if (node.nodeType === 3) {
                        covered.add(node);
                        if (!node.data || excluded(node.parentElement)) continue;
                        chunks.push({ node, value: node.data, visible: offsetsInColumn(node),
                            preservesBreaks: /^pre/u.test(styleOf(node.parentElement).whiteSpace || "") || styleOf(node.parentElement).whiteSpace === "break-spaces" });
                    } else if (node.nodeType === 1 && node.tagName.toLowerCase() === "br" && !excluded(node)) {
                        chunks.push({ node, value: "\n", visible: null, preservesBreaks: true });
                    }
                }
                return chunks;
            };
            const textFor = (chunks, startIndex, endIndex, firstOffset, lastOffset) => normalize(
                chunks.slice(startIndex, endIndex + 1).map((chunk, index, selected) => {
                    const start = index === 0 ? firstOffset : 0;
                    const end = index === selected.length - 1 ? lastOffset : chunk.value.length;
                    const value = chunk.value.slice(start, end);
                    return chunk.preservesBreaks ? value : value.replace(/\s+/gu, " ");
                }).join("")
            );
            const kindFor = element => {
                if (/^h[1-6]$/iu.test(element.tagName) || element.getAttribute("role") === "heading") return "heading";
                if (element.matches("a[href], a[aria-label], a[aria-labelledby]")) return "link";
                const links = element.querySelectorAll("a[href], a[aria-label], a[aria-labelledby]");
                if (links.length === 1 && normalize(links[0].textContent) === normalize(element.textContent)) return "link";
                return "paragraph";
            };
            const addBlock = (element, id, groupID = null) => {
                if (excluded(element)) return;
                const chunks = chunksIn(element);
                const visible = chunks.map((chunk, index) => chunk.visible ? index : -1).filter(index => index >= 0);
                if (!visible.length) return;
                const firstIndex = visible[0], lastIndex = visible[visible.length - 1];
                const first = chunks[firstIndex], last = chunks[lastIndex];
                const text = textFor(chunks, firstIndex, lastIndex, first.visible.start, last.visible.end);
                if (!text || decorationOnly(text)) return;
                const rect = union(visible.flatMap(index => chunks[index].visible.rects));
                if (!rect) return;
                const prefix = textFor(chunks, 0, lastIndex, 0, last.visible.end);
                const before = normalize(chunks.slice(0, firstIndex).map(chunk => chunk.value).join(""));
                const continuesFromPreviousPage = column > 0 && (first.visible.start > 0 || before.length > 0);
                const kind = kindFor(element);
                const row = { id, kind, text, continuesFromPreviousPage, rect };
                if (kind === "link") {
                    const link = element.matches("a") ? element : element.querySelector("a");
                    const label = link ? labels(link) : "";
                    if (label) row.text = label;
                }
                if (continuesFromPreviousPage) row.resumeText = prefix;
                entries.push({ node: first.node, row, groupID, sequence: sequence++ });
            };
            for (const paragraph of paragraphs) {
                if (paragraph.element && !paragraph.fallback) addBlock(paragraph.element, paragraph.id, paragraph.id);
            }
            // p 밖의 본문도 보존한다. 이미 처리한 문단의 텍스트는 중복하지 않는다.
            const fallback = paragraphs.find(paragraph => paragraph.fallback);
            if (fallback) addBlock(flow, fallback.id, fallback.id);
            // 독립 링크의 여러 텍스트 노드를 한 항목으로 보존한다.
            Array.from(flow.querySelectorAll("a[href], a[aria-label], a[aria-labelledby]")).forEach((link, index) => {
                if (excluded(link) || offPageParagraph(link) && normalize(link.textContent).length > 0) return;
                const walker = document.createTreeWalker(link, NodeFilter.SHOW_TEXT);
                const nodes = [];
                let text;
                while ((text = walker.nextNode())) nodes.push(text);
                if (nodes.some(text => covered.has(text))) return;
                const before = entries.length;
                addBlock(link, "bp-link-" + index);
                if (entries.length !== before || !labels(link)) return;
                const rect = union(Array.from(link.getClientRects()).map(clip).filter(Boolean));
                if (rect) entries.push({ node: link, row: { id: "bp-link-" + index, kind: "link", text: labels(link),
                    continuesFromPreviousPage: false, rect }, groupID: null, sequence: sequence++ });
            });
            const textWalker = document.createTreeWalker(flow, NodeFilter.SHOW_TEXT);
            let node, textIndex = 0;
            while ((node = textWalker.nextNode())) {
                const id = "bp-text-" + textIndex++;
                if (covered.has(node) || !normalize(node.data) || offPageParagraph(node.parentElement) || excluded(node.parentElement)) continue;
                const visible = offsetsInColumn(node);
                if (!visible) continue;
                const text = normalize(node.data.slice(visible.start, visible.end));
                const rect = union(visible.rects);
                if (!text || decorationOnly(text) || !rect) continue;
                const link = node.parentElement.closest("a[href], a[aria-label], a[aria-labelledby]");
                const row = { id, kind: link ? "link" : "paragraph", text: link ? labels(link) || text : text,
                    continuesFromPreviousPage: column > 0 && visible.start > 0, rect };
                if (row.continuesFromPreviousPage) row.resumeText = normalize(node.data.slice(0, visible.end));
                entries.push({ node, row, groupID: null, sequence: sequence++ });
            }
            Array.from(flow.querySelectorAll("img")).forEach((image, index) => {
                if (excluded(image)) return;
                const role = (image.getAttribute("role") || "").toLowerCase();
                if (role === "presentation" || role === "none") return;
                const text = labels(image) || normalize(image.getAttribute("alt"));
                if (!text) return;
                const rect = union(Array.from(image.getClientRects()).map(clip).filter(Boolean));
                if (!rect) return;
                const owner = paragraphs.find(paragraph => !paragraph.fallback && paragraph.element?.contains(image)) || fallback;
                entries.push({ node: image, row: { id: "bp-image-" + index, kind: "image", text,
                    continuesFromPreviousPage: false, rect }, groupID: owner?.id || null, sequence: sequence++ });
            });
            entries.sort(order);
            const firstText = entries.find(entry => entry.row.kind !== "image");
            if (firstText && !firstText.row.resumeText) firstText.row.resumeText = firstText.row.text;
            cache = { column, flow, width: bounds.width, height: bounds.height, entries };
            window.__bpReadingAccessibility = cache;
        }
        // 본문은 다시 측정하지 않고, 현재 메모 수와 안내문만 매번 갱신한다.
        const summaries = new Map();
        for (const paragraph of paragraphs) {
            const button = paragraph.button;
            const text = button ? normalize(button.getAttribute("aria-label") || button.textContent) : "";
            if (!text) continue;
            const belonging = cache.entries.map((entry, index) => ({ entry, index }))
                .filter(value => value.entry.groupID === paragraph.id);
            const textEntry = belonging.find(value => value.entry.row.kind !== "image");
            let insertion = textEntry?.index ?? belonging[belonging.length - 1]?.index;
            if (insertion === undefined) {
                insertion = -1;
                for (let index = 0; index < cache.entries.length; index++) {
                    const entry = cache.entries[index];
                    if (paragraph.element?.contains(entry.node)) insertion = index;
                    else if (paragraph.element && (paragraph.element.compareDocumentPosition(entry.node) & 2)) insertion = index;
                }
            }
            let rect = null;
            try { rect = union(Array.from(button.getClientRects()).map(clip).filter(Boolean)); } catch (_) {}
            if (!rect) {
                const fragments = (paragraph.fragments || []).map(fragment => clip(fragment)).filter(Boolean);
                const last = fragments[fragments.length - 1];
                rect = last ? { x: last.x, y: last.y + Math.max(last.height - 2, 0), width: Math.max(Math.min(last.width, 44), 1), height: 2 }
                    : { x: bounds.left, y: bounds.bottom - 2, width: 2, height: 2 };
            }
            const row = { id: paragraph.id + "-summary", kind: "summary", text, groupID: paragraph.id,
                continuesFromPreviousPage: false, rect };
            if (!summaries.has(insertion)) summaries.set(insertion, []);
            summaries.get(insertion).push(row);
        }
        const rows = [...(summaries.get(-1) || [])];
        cache.entries.forEach((entry, index) => {
            rows.push({ ...entry.row });
            rows.push(...(summaries.get(index) || []));
        });
        return rows;
    })();
    """#
}
