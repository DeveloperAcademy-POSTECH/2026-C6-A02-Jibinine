import Combine
import SwiftUI
import UIKit
import WebKit

/// 본문 문단의 안내 버튼과 기존 메모 모델·목록을 연결한다. 페이지마다 하나씩 소유한다.
@MainActor
final class ReadingParagraphMemoCoordinator: NSObject, WKScriptMessageHandler, UIAdaptivePresentationControllerDelegate {
    var onGroupingChanged: ((Bool) -> Void)?
    var onPageSummaryChanged: ((String?) -> Void)?
    var onRestorePageSummary: (() -> Void)?

    private weak var owner: UIViewController?
    private weak var webView: WKWebView?
    private let model: ReadingAnnotationsViewModel
    private let pageKey: String
    private var observations: Set<AnyCancellable> = []
    private var isReady = false
    private var isVisible = false
    private var appliedItems: [ReadingParagraphMemo]?
    private var groups: [String: [String]] = [:]
    private var pendingItems: [ReadingParagraphMemo]?
    private var refreshTask: Task<Void, Never>?
    private var restoreTask: Task<Void, Never>?
    private var restoreID = UUID()
    private var listController: UIViewController?
    private var openedGroup: String?
    private var pendingReturnGroup: String?

    init(owner: UIViewController, model: ReadingAnnotationsViewModel, pageKey: String, webView: WKWebView? = nil) {
        self.owner = owner
        self.model = model
        self.pageKey = pageKey
        self.webView = webView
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

    func pageReady() { isReady = true; refresh() }

    func setVisible(_ visible: Bool) {
        isVisible = visible
        if visible { refresh() }
        else { restoreID = UUID(); restoreTask?.cancel(); restoreTask = nil }
    }

    func openPageSummary() { open(groupID: "page") }

    private func refresh() {
        if let pendingReturnGroup, model.discussions?.selectedID == nil, listController == nil {
            restoreFocus(to: pendingReturnGroup)
        }
        guard isReady, isVisible, UIAccessibility.isVoiceOverRunning else {
            onGroupingChanged?(false)
            onPageSummaryChanged?(nil)
            webView?.isUserInteractionEnabled = false
            return
        }
        let items = ReadingParagraphMemoSource.items(model: model, pageKey: pageKey)
        guard let webView else {
            groups = items.isEmpty ? [:] : ["page": items.map(\.id)]
            onPageSummaryChanged?(items.isEmpty ? nil : "이 페이지에 메모 \(items.count)개가 있습니다.")
            onGroupingChanged?(!items.isEmpty)
            return
        }
        webView.isUserInteractionEnabled = true
        guard appliedItems != items else {
            onGroupingChanged?(!groups.isEmpty)
            return
        }
        pendingItems = items
        guard refreshTask == nil else { return }
        refreshTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.refreshTask = nil }
            while let snapshot = self.pendingItems {
                self.pendingItems = nil
                guard self.isVisible, UIAccessibility.isVoiceOverRunning else { return }
                let points = snapshot.map { ["id": $0.id, "x": $0.x, "y": $0.y] as [String: Any] }
                do {
                    let value = try await Self.runScript(
                        ReadingParagraphMemoScript.update, arguments: ["memos": points], in: webView
                    )
                    guard self.isVisible, UIAccessibility.isVoiceOverRunning else { return }
                    if self.pendingItems != nil { continue }
                    let allowed = Set(snapshot.map(\.id))
                    var nextGroups: [String: [String]] = [:]
                    for row in value as? [[String: Any]] ?? [] {
                        guard let id = row["id"] as? String, id.hasPrefix("bp-memos-"),
                              let ids = row["memoIDs"] as? [String] else { continue }
                        let valid = ids.filter { allowed.contains($0) }
                        if !valid.isEmpty { nextGroups[id] = valid }
                    }
                    self.groups = nextGroups
                    self.appliedItems = snapshot
                    self.onGroupingChanged?(!nextGroups.isEmpty)
                } catch {
                    // 안내 생성에 실패하면 본문과 기존 메모의 탐색 방식은 그대로 유지한다.
                    self.onGroupingChanged?(false)
                }
            }
        }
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
        let content = ReadingParagraphMemoList(model: model, pageKey: pageKey, memoIDs: ids,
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
        owner.present(host, animated: true)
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
            // 기존 대화 카드·시트가 닫힐 때까지 기다려 화면 뒤로 초점을 빼앗지 않는다.
            for _ in 0..<12 {
                guard !Task.isCancelled, self.restoreID == identifier, self.pendingReturnGroup == groupID,
                      self.isVisible, UIAccessibility.isVoiceOverRunning,
                      self.model.discussions?.selectedID == nil, let owner = self.owner,
                      owner.viewIfLoaded?.window != nil else { return }
                if !Self.hasPresentedController(above: owner) { break }
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
            }
            guard let owner = self.owner, !Self.hasPresentedController(above: owner) else { return }
            if let webView = self.webView {
                guard self.groups[groupID] != nil else { self.pendingReturnGroup = nil; return }
                do {
                    let value = try await Self.runScript(
                        ReadingParagraphMemoScript.restoreFocus, arguments: ["groupID": groupID], in: webView
                    )
                    guard !Task.isCancelled, self.restoreID == identifier,
                          self.pendingReturnGroup == groupID, self.isVisible else { return }
                    if let row = value as? [String: Any], let label = row["label"] as? String {
                        let rect = CGRect(x: (row["x"] as? NSNumber)?.doubleValue ?? 0,
                                          y: (row["y"] as? NSNumber)?.doubleValue ?? 0,
                                          width: 2, height: 2)
                        let screen = UIAccessibility.convertToScreenCoordinates(rect, in: webView)
                        let target = self.summaryElement(in: webView, label: label, near: screen.origin)
                        UIAccessibility.post(notification: .layoutChanged, argument: target)
                    }
                } catch { }
            } else {
                self.onRestorePageSummary?()
            }
            self.pendingReturnGroup = nil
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

    private func summaryElement(in root: NSObject, label: String, near point: CGPoint) -> NSObject? {
        var visited = Set<ObjectIdentifier>()
        var matches: [(NSObject, CGFloat)] = []
        func visit(_ element: NSObject, depth: Int) {
            guard depth < 32, visited.count < 2048,
                  visited.insert(ObjectIdentifier(element)).inserted, !element.accessibilityElementsHidden else { return }
            if element.isAccessibilityElement, element.accessibilityLabel == label {
                let frame = element.accessibilityFrame
                matches.append((element, abs(frame.minX - point.x) + abs(frame.minY - point.y)))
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
