//
//  EPUBReaderView.swift
//  BookPizza
//

import SwiftUI
import UIKit

/// SwiftUI의 페이지 상태와 UIKit의 책장 넘김 컨트롤러를 연결한다.
struct EPUBReaderView: UIViewControllerRepresentable {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let document: EPUBReadingDocument
    @Binding var currentPageIndex: Int
    let mode: EPUBReaderMode
    let annotations: ReadingAnnotationsViewModel?
    var displaysTwoPages = false
    var animatesPageChanges = true
    var focusesReadingStart = false
    var isReadingAccessibilityEnabled = true
    /// 음성 명령 "다음/이전 페이지"와 이 리더를 이어 주는 연결 고리
    var voicePageTurner: ReadingVoicePageTurner?
    var onCurlStateChange: (Bool) -> Void = { _ in }
    var onVoiceOverPageEnd: () -> Void = {}
    var onReadingStartFinished: () -> Void = {}
    var onInitialLoadingFinished: () -> Void = {}

    init(
        document: EPUBReadingDocument,
        currentPageIndex: Binding<Int>,
        annotations: ReadingAnnotationsViewModel,
        displaysTwoPages: Bool = false,
        animatesPageChanges: Bool = true,
        focusesReadingStart: Bool = false,
        isReadingAccessibilityEnabled: Bool = true,
        voicePageTurner: ReadingVoicePageTurner? = nil,
        onCurlStateChange: @escaping (Bool) -> Void = { _ in },
        onVoiceOverPageEnd: @escaping () -> Void = {},
        onReadingStartFinished: @escaping () -> Void = {},
        onInitialLoadingFinished: @escaping () -> Void = {}
    ) {
        self.document = document
        _currentPageIndex = currentPageIndex
        mode = .reading
        self.annotations = annotations
        self.displaysTwoPages = displaysTwoPages
        self.animatesPageChanges = animatesPageChanges
        self.focusesReadingStart = focusesReadingStart
        self.isReadingAccessibilityEnabled = isReadingAccessibilityEnabled
        self.voicePageTurner = voicePageTurner
        self.onCurlStateChange = onCurlStateChange
        self.onVoiceOverPageEnd = onVoiceOverPageEnd
        self.onReadingStartFinished = onReadingStartFinished
        self.onInitialLoadingFinished = onInitialLoadingFinished
    }

    init(
        document: EPUBReadingDocument,
        currentPageIndex: Binding<Int>,
        mode: EPUBReaderMode,
        displaysTwoPages: Bool = false,
        animatesPageChanges: Bool = true,
        onInitialLoadingFinished: @escaping () -> Void = {}
    ) {
        self.document = document
        _currentPageIndex = currentPageIndex
        self.mode = mode
        annotations = nil
        self.displaysTwoPages = displaysTwoPages
        self.animatesPageChanges = animatesPageChanges
        self.onInitialLoadingFinished = onInitialLoadingFinished
    }

    private var pageCount: Int {
        document.pageSequence(for: mode).totalPageCount
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIViewController(context: Context) -> EPUBZoomReaderController {
        let controller = EPUBZoomReaderController(
            pageCount: pageCount,
            selectedPageIndex: min(currentPageIndex, max(pageCount - 1, 0)),
            displaysTwoPages: displaysTwoPages,
            focusesReadingStart: focusesReadingStart && mode == .reading,
            makePage: { [document, mode, annotations] index in
                document.pageController(at: index, mode: mode, annotations: annotations)
            }
        )
        controller.onPageTurn = { [weak coordinator = context.coordinator] index in
            coordinator?.parent.currentPageIndex = index
        }
        controller.onCurlStateChange = { [weak coordinator = context.coordinator] turning in
            coordinator?.publishCurlState(turning)
        }
        controller.onVoiceOverPageEnd = { [weak coordinator = context.coordinator] in
            coordinator?.publishPageEndFocus()
        }
        controller.onReadingStartFinished = { [weak coordinator = context.coordinator] in
            coordinator?.publishReadingStartFinished()
        }
        controller.onInitialLoadingFinished = { [weak coordinator = context.coordinator] in
            coordinator?.publishInitialLoadingFinished()
        }
        // 음성 명령 "다음/이전 페이지": 이 리더로 넘기는 방법을 연결 고리에 넣어 둔다
        voicePageTurner?.connect { [weak controller] forward in
            controller?.turnPageForVoiceCommand(forward: forward) ?? .unavailable
        }

        controller.setReduceMotion(reduceMotion)
        controller.setReadingAccessibilityEnabled(isReadingAccessibilityEnabled)
        if let annotations {
            controller.onPencilDoubleTap = { [weak annotations] in
                guard let annotations else { return }
                annotations.setTool(annotations.tool == .erase ? .draw : .erase)
            }
            controller.setInteraction(
                pageTurningEnabled: !annotations.blocksPageTurning,
                zoomingEnabled: !annotations.blocksPageTurning
            )
        } else {
            controller.setInteraction(pageTurningEnabled: true, zoomingEnabled: true)
        }
        return controller
    }

    func updateUIViewController(_ controller: EPUBZoomReaderController, context: Context) {
        context.coordinator.parent = self
        controller.setReduceMotion(reduceMotion)
        controller.setReadingAccessibilityEnabled(isReadingAccessibilityEnabled)

        if let annotations {
            var markers: [Int: [ReadingMemberProgressMarker]] = [:]
            let members = annotations.discussions?.members.values.sorted {
                $0.participant.userId < $1.participant.userId
            } ?? []
            for member in members {
                let participant = member.participant
                guard participant.userId != annotations.userID,
                      participant.currentPage > 0,
                      participant.currentPage <= pageCount,
                      let character = RoomCardCharacter(participantColor: participant.color) else {
                    continue
                }
                let nickname = member.user?.nickname.trimmingCharacters(in: .whitespacesAndNewlines)
                markers[participant.currentPage - 1, default: []].append(
                    ReadingMemberProgressMarker(
                        id: participant.userId,
                        character: character,
                        nickname: nickname.flatMap { $0.isEmpty ? nil : $0 } ?? String(localized: "멤버")
                    )
                )
            }
            controller.setMemberProgressMarkers(markers)
            controller.setInteraction(
                pageTurningEnabled: !annotations.blocksPageTurning,
                zoomingEnabled: !annotations.blocksPageTurning
            )
        } else {
            controller.setMemberProgressMarkers([:])
            controller.setInteraction(pageTurningEnabled: true, zoomingEnabled: true)
        }

        if context.coordinator.pageRequests.consume(currentPageIndex) {
            controller.showPage(at: currentPageIndex, animated: animatesPageChanges)
        }
    }

    static func dismantleUIViewController(
        _ controller: EPUBZoomReaderController,
        coordinator: Coordinator
    ) {
        coordinator.stop()
        controller.stopPaging()
    }

    final class Coordinator {
        var parent: EPUBReaderView
        var pageRequests: EPUBPageRequestTracker
        private var isActive = true
        private var curlStateRevision = 0

        init(parent: EPUBReaderView) {
            self.parent = parent
            pageRequests = EPUBPageRequestTracker(pageIndex: parent.currentPageIndex)
        }

        func publishCurlState(_ turning: Bool) {
            curlStateRevision += 1
            let revision = curlStateRevision
            // 버튼으로 페이지를 바꾸면 SwiftUI 갱신 도중 호출될 수 있어 다음 순서에 반영한다.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isActive, self.curlStateRevision == revision else { return }
                self.parent.onCurlStateChange(turning)
            }
        }

        func stop() { isActive = false; curlStateRevision += 1 }

        func publishPageEndFocus() {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isActive else { return }
                self.parent.onVoiceOverPageEnd()
            }
        }

        func publishReadingStartFinished() {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isActive else { return }
                self.parent.onReadingStartFinished()
            }
        }

        func publishInitialLoadingFinished() {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isActive else { return }
                self.parent.onInitialLoadingFinished()
            }
        }
    }
}

/// SwiftUI의 상태 갱신과 실제 페이지 이동 명령을 구분한다.
struct EPUBPageRequestTracker {
    private var lastPageIndex: Int

    init(pageIndex: Int) { lastPageIndex = pageIndex }

    mutating func consume(_ pageIndex: Int) -> Bool {
        guard pageIndex != lastPageIndex else { return false }
        lastPageIndex = pageIndex
        return true
    }
}

/// 두 측정 화면을 실제 화면 계층 안에 나란히 둬 WebKit의 프레임 준비가 계속 실행되게 한다.
struct EPUBPreparationViews: View {
    let controllers: [EPUBHTMLPageController]
    var body: some View {
        HStack(spacing: 0) {
            ForEach(controllers, id: \.self) { controller in
                EPUBPreparationView(controller: controller)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 준비용 WebKit도 실제 화면 계층에 유지. 위에 진행 표시를 덮어 보여 줌.
struct EPUBPreparationView: UIViewControllerRepresentable {
    let controller: EPUBHTMLPageController
    func makeUIViewController(context: Context) -> EPUBHTMLPageController { controller }
    func updateUIViewController(_ controller: EPUBHTMLPageController, context: Context) {}
}

/// 키보드가 본문 높이를 줄여도 한 쪽/두 쪽 모드가 바뀌지 않게 창 크기로 판단.
struct ReadingWindowSizeObserver: UIViewRepresentable {
    let onChange: (CGSize) -> Void
    func makeUIView(context: Context) -> WindowView {
        let view = WindowView()
        view.onChange = onChange
        view.isUserInteractionEnabled = false
        return view
    }
    func updateUIView(_ view: WindowView, context: Context) { view.onChange = onChange }

    final class WindowView: UIView {
        var onChange: ((CGSize) -> Void)?
        private var previousSize: CGSize?
        override func didMoveToWindow() { super.didMoveToWindow(); reportSize() }
        override func layoutSubviews() { super.layoutSubviews(); reportSize() }
        private func reportSize() {
            guard let size = window?.bounds.size, size != previousSize else { return }
            previousSize = size
            DispatchQueue.main.async { [weak self] in self?.onChange?(size) }
        }
    }
}
