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

/// 생성된 대화는 작성자 색상으로 표시한다. 내 아이콘만 같은 페이지 안에서 끌어 이동한다.
@MainActor
final class ReadingCreatedDiscussionMarkerView: UIButton, UIGestureRecognizerDelegate {
    private let circle = UIImageView(image: UIImage(named: "circle-selected")?.withRenderingMode(.alwaysTemplate))
    private let icon = UIImageView(image: UIImage(named: "comment")?.withRenderingMode(.alwaysTemplate))
    private let onSelect: () -> Void
    private let onMoveBegan: () -> Bool
    private let onMove: (CGPoint) -> Void
    private var canMove = false
    private var initialCenter = CGPoint.zero
    private(set) var isMoving = false
    private lazy var moveGesture = UIPanGestureRecognizer(target: self, action: #selector(dragMarker(_:)))

    init(onSelect: @escaping () -> Void, onMoveBegan: @escaping () -> Bool, onMove: @escaping (CGPoint) -> Void) {
        self.onSelect = onSelect
        self.onMoveBegan = onMoveBegan
        self.onMove = onMove
        super.init(frame: .zero)
        circle.contentMode = .scaleAspectFit
        icon.contentMode = .scaleAspectFit
        addSubview(circle); addSubview(icon)
        addTarget(self, action: #selector(openDiscussion), for: .touchUpInside)
        accessibilityLabel = "대화의 장 열기"
        moveGesture.maximumNumberOfTouches = 1
        moveGesture.delegate = self
        addGestureRecognizer(moveGesture)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(selected: Bool, color: UIColor, canMove: Bool) {
        self.canMove = canMove
        if moveGesture.isEnabled != canMove { moveGesture.isEnabled = canMove }
        isSelected = selected
        circle.isHidden = !selected
        circle.tintColor = color
        icon.tintColor = color
        accessibilityValue = selected ? "선택됨" : ""
        accessibilityHint = canMove ? "탭하면 대화를 열고, 드래그하면 위치를 이동합니다." : "탭하면 대화를 엽니다."
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        // 아이콘 위에서 시작한 이동은 책장 넘김·확대된 화면 이동보다 우선한다.
        var ancestor = superview
        while let view = ancestor {
            for case let pan as UIPanGestureRecognizer in view.gestureRecognizers ?? [] {
                pan.require(toFail: moveGesture)
            }
            ancestor = view.superview
        }
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === moveGesture { return canMove && superview?.bounds.isEmpty == false }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }

    @objc private func dragMarker(_ gesture: UIPanGestureRecognizer) {
        guard let canvas = superview, canvas.bounds.width > 0, canvas.bounds.height > 0 else { return }
        if gesture.state == .began {
            initialCenter = center
            isMoving = true
            guard onMoveBegan() else {
                isMoving = false
                gesture.isEnabled = false
                gesture.isEnabled = canMove
                return
            }
        }
        guard isMoving else { return }
        if gesture.state == .cancelled || gesture.state == .failed {
            center = initialCenter
            isMoving = false
            return
        }
        let delta = gesture.translation(in: canvas)
        let halfWidth = min(frame.width / 2, canvas.bounds.width / 2)
        let halfHeight = min(frame.height / 2, canvas.bounds.height / 2)
        center = CGPoint(
            x: min(max(initialCenter.x + delta.x, canvas.bounds.minX + halfWidth), canvas.bounds.maxX - halfWidth),
            y: min(max(initialCenter.y + delta.y, canvas.bounds.minY + halfHeight), canvas.bounds.maxY - halfHeight)
        )
        if gesture.state == .ended {
            isMoving = false
            onMove(CGPoint(x: (center.x - canvas.bounds.minX) / canvas.bounds.width,
                           y: (center.y - canvas.bounds.minY) / canvas.bounds.height))
        }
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
