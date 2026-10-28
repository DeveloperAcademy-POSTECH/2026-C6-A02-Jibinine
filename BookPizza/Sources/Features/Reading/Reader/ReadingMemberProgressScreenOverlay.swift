import SwiftUI
import UIKit

/// 책 본문과 독립적으로 창의 아래쪽 양 끝에 멤버 진도를 표시한다.
struct ReadingMemberProgressScreenOverlay: UIViewRepresentable {
    let left: [ReadingMemberProgressMarker]
    let right: [ReadingMemberProgressMarker]

    func makeUIView(context: Context) -> ReadingMemberProgressScreenView {
        ReadingMemberProgressScreenView()
    }

    func updateUIView(_ view: ReadingMemberProgressScreenView, context: Context) {
        view.setMarkers(left: left, right: right)
    }
}

final class ReadingMemberProgressScreenView: UIView, UIPopoverPresentationControllerDelegate {
    private let leftCorner = ReadingMemberProgressCornerView()
    private let rightCorner = ReadingMemberProgressCornerView()
    private var leftMarkers: [ReadingMemberProgressMarker] = []
    private var rightMarkers: [ReadingMemberProgressMarker] = []
    private weak var nicknamePopover: UIViewController?
    private var selectedMemberID: String?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        [leftCorner, rightCorner].forEach { corner in
            addSubview(corner)
            corner.onSelect = { [weak self] marker, source in self?.showNickname(marker, source: source) }
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setMarkers(left: [ReadingMemberProgressMarker], right: [ReadingMemberProgressMarker]) {
        guard leftMarkers != left || rightMarkers != right else { return }
        dismissNickname()
        leftMarkers = left
        rightMarkers = right
        leftCorner.setMarkers(left, mirrored: true)
        rightCorner.setMarkers(right, mirrored: false)
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let height = min(80, bounds.height, bounds.width / ReadingMemberProgressCornerView.foldAspectRatio)
        let foldWidth = height * ReadingMemberProgressCornerView.foldAspectRatio
        let step = height * 45 / 80
        func width(for count: Int) -> CGFloat {
            count == 0 ? 0 : min(bounds.width, foldWidth + CGFloat(count - 1) * step)
        }
        let leftWidth = width(for: leftMarkers.count)
        let rightWidth = width(for: rightMarkers.count)
        leftCorner.frame = CGRect(x: bounds.minX, y: bounds.maxY - height, width: leftWidth, height: height)
        rightCorner.frame = CGRect(x: bounds.maxX - rightWidth, y: bounds.maxY - height,
                                   width: rightWidth, height: height)
        leftCorner.layoutIfNeeded()
        rightCorner.layoutIfNeeded()
    }

    // 화면 전체를 덮더라도 캐릭터 버튼만 터치하고 본문과 페이지 조작은 통과시킨다.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden, alpha > 0, isUserInteractionEnabled else { return nil }
        for corner in [rightCorner, leftCorner] {
            if let hit = corner.hitTest(convert(point, to: corner), with: event) { return hit }
        }
        return nil
    }

    private func showNickname(_ marker: ReadingMemberProgressMarker, source: UIView) {
        guard window != nil else { return }
        if selectedMemberID == marker.id { dismissNickname(); return }
        guard nicknamePopover == nil, let presenter = presentingController(),
              presenter.presentedViewController == nil else { return }

        let font = UIFont(name: "Pretendard-SemiBold", size: 14) ?? .systemFont(ofSize: 14, weight: .semibold)
        let measurement = UILabel()
        measurement.font = font
        measurement.text = marker.nickname
        measurement.numberOfLines = 2
        let textSize = measurement.sizeThatFits(CGSize(width: 200, height: CGFloat.greatestFiniteMagnitude))
        let content = Text(marker.nickname)
            .font(.custom("Pretendard-SemiBold", size: 14))
            .foregroundStyle(Color(uiColor: marker.character.participantColor.annotationUIColor))
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .padding(.horizontal, 16)
            .padding(.bottom, 2)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .ignoresSafeArea()
        let popover = UIHostingController(rootView: content)
        popover.view.backgroundColor = .clear
        popover.preferredContentSize = CGSize(width: max(80, min(textSize.width + 32, 232)),
                                               height: max(44, textSize.height + 20))
        popover.modalPresentationStyle = .popover
        guard let presentation = popover.popoverPresentationController else { return }
        presentation.sourceView = source
        presentation.sourceRect = source.bounds
        presentation.permittedArrowDirections = [.up, .down]
        presentation.delegate = self
        nicknamePopover = popover
        selectedMemberID = marker.id
        presenter.present(popover, animated: true)
    }

    private func presentingController() -> UIViewController? {
        var responder: UIResponder? = self
        while let current = responder {
            if let controller = current as? UIViewController { return controller }
            responder = current.next
        }
        return nil
    }

    private func dismissNickname() {
        nicknamePopover?.dismiss(animated: false)
        nicknamePopover = nil
        selectedMemberID = nil
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { dismissNickname() }
    }

    func adaptivePresentationStyle(for controller: UIPresentationController) -> UIModalPresentationStyle {
        .none
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        guard presentationController.presentedViewController === nicknamePopover else { return }
        nicknamePopover = nil
        selectedMemberID = nil
    }
}

#if DEBUG
#Preview("멤버 진도 · 닉네임 팝오버") {
    ZStack {
        Color.white.ignoresSafeArea()
        VStack(alignment: .leading, spacing: 20) {
            Text("읽는 중")
                .font(.headline)
            Text("캐릭터를 눌러 닉네임 팝오버를 확인해 보세요.")
                .font(.body)
            Text("함께 읽는 책에 서로의 진도가 표시됩니다.\n멤버가 마지막으로 읽은 쪽을 확인해 보세요.")
                .font(.body)
                .foregroundStyle(.secondary)
            Spacer()
            Text("188 / 189")
                .frame(maxWidth: .infinity)
                .foregroundStyle(.secondary)
                .padding(.bottom, 24)
        }
        .padding(32)
        ReadingMemberProgressScreenOverlay(
            left: [],
            right: [
                ReadingMemberProgressMarker(id: "preview-tomato", character: .tomato, nickname: "토미"),
                ReadingMemberProgressMarker(id: "preview-basil", character: .basil, nickname: "바즈")
            ]
        )
        .ignoresSafeArea()
    }
}
#endif
