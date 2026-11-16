import SwiftUI
import UIKit

/// 본문과 같은 기준 크기에 소감과 필기를 얹는다. EPUB 원본과 공용 메모 모델은 바꾸지 않는다.
@MainActor
final class ReadingReflectionPageController: UIViewController, ReadingPagePositioning {
    var pagePlacement: ReadingPagePlacement = .centered {
        didSet {
            previousSize = nil
            if isViewLoaded { view.setNeedsLayout() }
        }
    }
    private let layout: EPUBLayoutProfile
    private let pageContainer = UIView()
    private let heading = UIHostingController(rootView: ReadingReflectionHeading())
    private let annotationOverlay: AnnotationOverlayView
    private var previousSize: CGSize?
    private var paragraphMemos: ReadingParagraphMemoCoordinator?
    private let memoSummaryButton = UIButton(type: .custom)

    init(layout: EPUBLayoutProfile, annotations: ReadingAnnotationsViewModel, pageKey: String) {
        self.layout = layout
        annotationOverlay = AnnotationOverlayView(model: annotations, pageKey: pageKey)
        super.init(nibName: nil, bundle: nil)
        let coordinator = ReadingParagraphMemoCoordinator(owner: self, model: annotations, pageKey: pageKey)
        coordinator.onGroupingChanged = { [weak self] grouped in self?.annotationOverlay.usesGroupedVoiceOverMemos = grouped }
        coordinator.onPageSummaryChanged = { [weak self] label in
            guard let self else { return }
            self.memoSummaryButton.accessibilityLabel = label
            let voiceOver = VoiceOverLocalization(isVoiceOverEnabled: UIAccessibility.isVoiceOverRunning)
            self.memoSummaryButton.accessibilityHint = voiceOver("reading.memo.page.hint", "두 번 탭하면 메모를 확인합니다.")
            self.memoSummaryButton.isHidden = label == nil
        }
        coordinator.onRestorePageSummary = { [weak self] in
            guard let self, !self.memoSummaryButton.isHidden else { return }
            UIAccessibility.post(notification: .layoutChanged, argument: self.memoSummaryButton)
        }
        paragraphMemos = coordinator
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() {
        view = UIView()
        view.backgroundColor = EPUBReadingAppearance.background
        view.clipsToBounds = true
        pageContainer.backgroundColor = UIColor(Color.surfaceCard)
        pageContainer.layer.cornerRadius = 16
        pageContainer.layer.cornerCurve = .continuous
        pageContainer.clipsToBounds = true
        view.addSubview(pageContainer)

        addChild(heading)
        heading.view.backgroundColor = .clear
        heading.view.isUserInteractionEnabled = false
        pageContainer.addSubview(heading.view)
        heading.didMove(toParent: self)
        pageContainer.addSubview(annotationOverlay)
        memoSummaryButton.isHidden = true
        memoSummaryButton.accessibilityHint = VoiceOverLocalization(isVoiceOverEnabled: UIAccessibility.isVoiceOverRunning)("reading.memo.page.hint", "두 번 탭하면 메모를 확인합니다.")
        memoSummaryButton.addTarget(self, action: #selector(openPageMemos), for: .touchUpInside)
        pageContainer.addSubview(memoSummaryButton)
        if let headingView = heading.view {
            pageContainer.accessibilityElements = [headingView, memoSummaryButton, annotationOverlay]
        }
        paragraphMemos?.pageReady()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        paragraphMemos?.setVisible(true)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        paragraphMemos?.setVisible(false)
    }

    @objc private func openPageMemos() { paragraphMemos?.openPageSummary() }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let size = view.bounds.size
        guard size.width > 0, size.height > 0, previousSize != size else { return }
        previousSize = size
        let availableBounds: CGRect
        switch pagePlacement {
        case .centered:
            availableBounds = view.bounds.insetBy(dx: min(16, size.width / 4),
                                                 dy: min(12, size.height / 4))
        case .leading, .trailing:
            availableBounds = view.bounds
        }
        let pageFrame = pagePlacement.frame(pageSize: layout.pageSize, in: availableBounds)
        let scale = pageFrame.width / layout.width
        pageContainer.bounds = CGRect(origin: .zero, size: layout.pageSize)
        pageContainer.center = CGPoint(x: pageFrame.midX, y: pageFrame.midY)
        pageContainer.transform = CGAffineTransform(scaleX: scale, y: scale)
        heading.view.frame = CGRect(x: 28, y: 28, width: layout.width - 56, height: 48)
        annotationOverlay.frame = pageContainer.bounds
        annotationOverlay.displayScale = scale
        memoSummaryButton.frame = CGRect(x: 28, y: layout.height - 60, width: layout.width - 56, height: 44)
    }
}

private struct ReadingReflectionHeading: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image("pen")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 20, height: 20)
                .foregroundStyle(Color.iconAccent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("교환독서 소감")
                    .font(Font.Pretendard.title2)
                    .tracking(-0.36)
                    .foregroundStyle(Color.textAccent)
                    .accessibilityLabel(voiceOver("reading.reflection.title", "교환독서 소감"))
                Text("함께 읽은 소감을 자유롭게 남겨 주세요.")
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textTertiary)
                    .accessibilityLabel(voiceOver("reading.reflection.instructions", "함께 읽은 소감을 자유롭게 남겨 주세요."))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// 소감이 보이는 마지막 펼침에서만 다음 단계를 확인한다. 리뷰 화면 연결은 여기서 하지 않는다.
struct ReadingReflectionControls<Pages: View>: View {
    @Environment(\.appWindowLayout) private var windowLayout
    var pagesOnTrailingEdge = false
    let onNext: () -> Void
    @ViewBuilder let pages: () -> Pages

    var body: some View {
        Group {
            if AppLayout.isPhone {
                // 버튼이 쪽 이동 컨트롤 위에 쌓이면 본문 높이가 줄어 소감 페이지가 작아진다.
                // 쪽 이동 컨트롤만 자리를 차지하고, 버튼은 독서 화면이 본문 위 레이어에 따로 올린다.
                pages()
                    .frame(maxWidth: .infinity, alignment: pagesOnTrailingEdge ? .trailing : .center)
            } else {
                ViewThatFits(in: .horizontal) {
                    horizontalControls
                    VStack(alignment: .trailing, spacing: 12) {
                        pages()
                            .frame(maxWidth: .infinity, alignment: pagesOnTrailingEdge ? .trailing : .center)
                        nextButton
                    }
                }
            }
        }
        .padding(.horizontal, windowLayout.horizontalPadding)
    }

    private var horizontalControls: some View {
        HStack {
            if pagesOnTrailingEdge {
                nextButton
                Spacer(minLength: 8)
                pages()
            } else {
                Color.clear.frame(width: 140, height: 52).accessibilityHidden(true)
                Spacer(minLength: 0)
                pages()
                Spacer(minLength: 0)
                nextButton
            }
        }
    }

    private var nextButton: some View {
        ReadingReflectionNextButton(action: onNext)
    }}

/// 소감 페이지의 다음 단계 버튼. 아이폰에서는 독서 화면이 본문 위 레이어에 직접 올린다.
struct ReadingReflectionNextButton: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    let action: () -> Void

    var body: some View {
        Button("다음으로", action: action)
            .buttonStyle(.primary)
            .accessibilityLabel(voiceOver("reading.reflection.next", "다음으로"))
            .frame(width: 140)
    }
}
