//
//  EPUBReaderView.swift
//  BookPizza
//

import SwiftUI
import UIKit

struct EPUBReaderView: UIViewControllerRepresentable {
    let document: EPUBReadingDocument
    @Binding var currentPageIndex: Int
    @ObservedObject var annotations: ReadingAnnotationsViewModel
    var displaysTwoPages = false
    var animatesPageChanges = true

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIViewController(context: Context) -> EPUBPageCurlController {
        let controller = EPUBPageCurlController(
            pageCount: document.pageCount, selectedPageIndex: currentPageIndex,
            displaysTwoPages: displaysTwoPages,
            makePage: { [document, annotations] index in
                document.pageController(at: index, annotations: annotations)
            }
        )
        controller.onPageTurn = { [weak coordinator = context.coordinator] index in
            coordinator?.parent.currentPageIndex = index
        }
        controller.setPagingEnabled(!annotations.blocksPageTurning)
        return controller
    }

    func updateUIViewController(_ controller: EPUBPageCurlController, context: Context) {
        context.coordinator.parent = self
        controller.setPagingEnabled(!annotations.blocksPageTurning)
        controller.showPage(at: currentPageIndex, animated: animatesPageChanges)
    }

    static func dismantleUIViewController(_ controller: EPUBPageCurlController, coordinator: Coordinator) {
        controller.stopPaging()
    }

    final class Coordinator {
        var parent: EPUBReaderView
        init(parent: EPUBReaderView) { self.parent = parent }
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
