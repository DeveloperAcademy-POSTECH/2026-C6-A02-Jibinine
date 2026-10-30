//
//  EPUBReaderView.swift
//  BookPizza
//

import SwiftUI
import UIKit

/// SwiftUI의 페이지 상태와 UIKit의 책장 넘김 컨트롤러를 연결한다.
struct EPUBReaderView: UIViewControllerRepresentable {
    let document: EPUBReadingDocument
    @Binding var currentPageIndex: Int
    @ObservedObject var annotations: ReadingAnnotationsViewModel
    var displaysTwoPages = false
    var animatesPageChanges = true

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIViewController(context: Context) -> EPUBZoomReaderController {
        let controller = EPUBZoomReaderController(
            pageCount: document.pageCount, selectedPageIndex: currentPageIndex,
            displaysTwoPages: displaysTwoPages,
            makePage: { [document, annotations] index in
                document.pageController(at: index, annotations: annotations)
            }
        )
        // 손으로 넘김을 완료한 쪽수를 ReadingView의 participant.currentPage까지 돌려보낸다.
        controller.onPageTurn = { [weak coordinator = context.coordinator] index in
            coordinator?.parent.currentPageIndex = index
        }
        // 두 번 두드릴 때마다 펜과 지우개를 전환한다. 다른 도구에서는 먼저 지우개로 전환한다.
        // 툴바와 같은 경로로 처리해 작성 중인 내용 저장과 선택 표시도 함께 갱신한다.
        controller.onPencilDoubleTap = { [weak annotations] in
            guard let annotations else { return }
            annotations.setTool(annotations.tool == .erase ? .draw : .erase)
        }
        controller.setInteraction(pageTurningEnabled: !annotations.blocksPageTurning,
                                  zoomingEnabled: annotations.tool == .read && !annotations.blocksPageTurning)
        return controller
    }

    func updateUIViewController(_ controller: EPUBZoomReaderController, context: Context) {
        context.coordinator.parent = self
        // 미리 만들어 둔 다음 페이지에도 인덱스가 붙어 있어야 넘기는 동안 함께 보인다.
        var markers: [Int: [ReadingMemberProgressMarker]] = [:]
        let members = annotations.discussions?.members.values.sorted {
            $0.participant.userId < $1.participant.userId
        } ?? []
        for member in members {
            let participant = member.participant
            guard participant.userId != annotations.userID,
                  participant.currentPage > 0, participant.currentPage <= document.pageCount,
                  let character = RoomCardCharacter(participantColor: participant.color) else { continue }
            let nickname = member.user?.nickname.trimmingCharacters(in: .whitespacesAndNewlines)
            markers[participant.currentPage - 1, default: []].append(
                ReadingMemberProgressMarker(id: participant.userId, character: character,
                                            nickname: nickname.flatMap { $0.isEmpty ? nil : $0 } ?? "멤버")
            )
        }
        controller.setMemberProgressMarkers(markers)
        controller.setInteraction(pageTurningEnabled: !annotations.blocksPageTurning,
                                  zoomingEnabled: annotations.tool == .read && !annotations.blocksPageTurning)
        // 도구/메모/툴바만 갱신된 경우에는 같은 페이지를 다시 이동시키지 않는다.
        if context.coordinator.pageRequests.consume(currentPageIndex) {
            controller.showPage(at: currentPageIndex, animated: animatesPageChanges)
        }
    }

    static func dismantleUIViewController(_ controller: EPUBZoomReaderController, coordinator: Coordinator) {
        controller.stopPaging()
    }

    final class Coordinator {
        var parent: EPUBReaderView
        var pageRequests: EPUBPageRequestTracker
        init(parent: EPUBReaderView) {
            self.parent = parent
            pageRequests = EPUBPageRequestTracker(pageIndex: parent.currentPageIndex)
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
