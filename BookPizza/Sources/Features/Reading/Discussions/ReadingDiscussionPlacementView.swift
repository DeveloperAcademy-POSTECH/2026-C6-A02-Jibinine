import SwiftUI
import UIKit

/// 대화·사진·음성 도구를 선택했을 때 3초 동안 본문 위에 표시하는 안내.
struct ReadingPlacementHintView: View {
    @Environment(\.appWindowLayout) private var windowLayout
    let message: String

    var body: some View {
        HStack(spacing: 10) {
            Image("touch")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
                .foregroundStyle(Color.iconOnAccent)
                .accessibilityHidden(true)
            Text(message)
                .font(Font.Pretendard.body)
                .foregroundStyle(.white)
                .fixedSize(horizontal: !windowLayout.usesCompactLayout, vertical: true)
        }
        .padding(20)
        .background {
            RoundedRectangle(cornerRadius: 16)
                .fill(.ultraThinMaterial)
                .overlay {
                    RoundedRectangle(cornerRadius: 16).fill(Color.overlayScrim)
                }
        }
        .allowsHitTesting(false)
    }
}

/// 대화 생성 전의 위치 표시와 작성 시트를 여는 생성하기 말풍선.
@MainActor
final class ReadingDiscussionMarkerView: UIView {
    private let marker = UIButton(type: .custom)
    private let markerIcon = UIImageView(image: UIImage(named: "circle-selected")?.withRenderingMode(.alwaysTemplate))
    private let bubble = UIButton(type: .custom)
    private let title = UILabel()
    private let pointerContainer = UIView()
    private let pointer = UIImageView(image: UIImage(named: "reading-discussion-pointer"))
    private let onSelect: () -> Void
    private let onCreate: () -> Void
    private var selected = false

    init(onSelect: @escaping () -> Void, onCreate: @escaping () -> Void) {
        self.onSelect = onSelect
        self.onCreate = onCreate
        super.init(frame: .zero)
        markerIcon.tintColor = UIColor(Color.iconAccent)
        markerIcon.contentMode = .scaleAspectFit
        marker.addSubview(markerIcon)
        marker.addTarget(self, action: #selector(selectMarker), for: .touchUpInside)
        marker.accessibilityLabel = "대화 위치"
        addSubview(marker)

        bubble.backgroundColor = UIColor(Color.actionPrimaryBackground)
        bubble.layer.cornerRadius = 16
        title.text = "생성하기"
        title.font = UIFont(name: "Pretendard-SemiBold", size: 16) ?? .systemFont(ofSize: 16, weight: .semibold)
        title.textColor = UIColor(Color.textOnAccent)
        title.textAlignment = .center
        bubble.addSubview(title)
        title.isUserInteractionEnabled = false
        bubble.addTarget(self, action: #selector(createDiscussion), for: .touchUpInside)
        bubble.accessibilityLabel = "생성하기"
        addSubview(bubble)

        pointer.image = pointer.image?.withRenderingMode(.alwaysTemplate)
        pointer.tintColor = UIColor(Color.actionPrimaryBackground)
        pointer.contentMode = .scaleAspectFit
        pointerContainer.addSubview(pointer)
        addSubview(pointerContainer)
        configure(selected: false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(selected: Bool) {
        self.selected = selected
        marker.isSelected = selected
        bubble.isHidden = !selected
        pointerContainer.isHidden = !selected
    }

    /// 본문 배율은 상쇄해 아이콘은 항상 24pt로 표시하고, 위치는 해당 페이지의 비율 좌표를 따른다.
    func place(at position: CGPoint, pageSize: CGSize, displayScale: CGFloat) {
        let scale = max(displayScale, 0.01)
        let size = CGSize(width: pageSize.width * scale, height: pageSize.height * scale)
        let anchor = CGPoint(x: min(max(position.x * size.width, 12), max(size.width - 12, 12)),
                             y: min(max(position.y * size.height, 12), max(size.height - 12, 12)))
        let above = anchor.y + 78 > size.height
        let origin = CGPoint(x: min(max(anchor.x - 52, 0), max(size.width - 104, 0)),
                             y: above ? anchor.y - 78 : anchor.y - 12)
        transform = .identity
        bounds = CGRect(x: 0, y: 0, width: 104, height: 90)
        center = CGPoint(x: (origin.x + 52) / scale, y: (origin.y + 45) / scale)
        transform = CGAffineTransform(scaleX: 1 / scale, y: 1 / scale)

        let localAnchor = CGPoint(x: anchor.x - origin.x, y: above ? 78 : 12)
        marker.frame = CGRect(x: localAnchor.x - 22, y: localAnchor.y - 22, width: 44, height: 44)
        // 탭 영역은 44pt지만 실제 에셋의 표시는 Figma와 같은 24pt로 유지한다.
        markerIcon.frame = CGRect(x: 10, y: 10, width: 24, height: 24)
        bubble.frame = CGRect(x: 0, y: above ? 0 : 38, width: 104, height: 52)
        title.frame = bubble.bounds.insetBy(dx: 24, dy: 0)

        pointerContainer.transform = .identity
        pointerContainer.frame = CGRect(x: localAnchor.x - 14.5, y: above ? 38 : 23, width: 29, height: 29)
        pointer.frame = CGRect(x: 4.1343, y: 3, width: 20.7314, height: 18.75)
        if above { pointerContainer.transform = CGAffineTransform(scaleX: 1, y: -1) }
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, !isHidden, alpha > 0 else { return nil }
        if selected, bubble.frame.contains(point) || pointerContainer.frame.contains(point) { return bubble }
        return marker.frame.contains(point) ? marker : nil
    }

    @objc private func selectMarker() { onSelect() }
    @objc private func createDiscussion() { onCreate() }
}

/// 생성된 대화는 회색 comment, 선택했을 때만 작성자의 현재 색상과 circle-selected를 함께 표시한다.
@MainActor
final class ReadingCreatedDiscussionMarkerView: UIButton {
    private let circle = UIImageView(image: UIImage(named: "circle-selected")?.withRenderingMode(.alwaysTemplate))
    private let icon = UIImageView(image: UIImage(named: "comment")?.withRenderingMode(.alwaysTemplate))
    private let onSelect: () -> Void

    init(onSelect: @escaping () -> Void) {
        self.onSelect = onSelect
        super.init(frame: .zero)
        circle.contentMode = .scaleAspectFit
        icon.contentMode = .scaleAspectFit
        addSubview(circle); addSubview(icon)
        addTarget(self, action: #selector(openDiscussion), for: .touchUpInside)
        accessibilityLabel = "대화의 장 열기"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(selected: Bool, color: UIColor) {
        isSelected = selected
        circle.isHidden = !selected
        circle.tintColor = color
        icon.tintColor = color
        accessibilityValue = selected ? "선택됨" : ""
    }

    func place(at position: CGPoint, pageSize: CGSize, displayScale: CGFloat) {
        let scale = max(displayScale, 0.01)
        let size = CGSize(width: pageSize.width * scale, height: pageSize.height * scale)
        let anchor = CGPoint(x: min(max(position.x * size.width, 33), max(size.width - 33, 33)),
                             y: min(max(position.y * size.height, 33), max(size.height - 33, 33)))
        transform = .identity
        bounds = CGRect(x: 0, y: 0, width: 66, height: 66)
        center = CGPoint(x: anchor.x / scale, y: anchor.y / scale)
        transform = CGAffineTransform(scaleX: 1 / scale, y: 1 / scale)
        circle.frame = CGRect(x: 6, y: 27, width: 36, height: 36)
        icon.frame = CGRect(x: 18, y: 18, width: 30, height: 30)
    }

    @objc private func openDiscussion() { onSelect() }
}
