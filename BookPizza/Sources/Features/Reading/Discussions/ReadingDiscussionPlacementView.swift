import SwiftUI
import UIKit

/// 대화·사진·음성 도구를 선택했을 때 3초 동안 본문 위에 표시하는 안내.
struct ReadingPlacementHintView: View {
    @Environment(\.appWindowLayout) private var windowLayout
    let message: String
    var spokenMessage: String? = nil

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
                .accessibilityLabel(spokenMessage ?? message)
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
    private let icon = UIImageView(image: UIImage(named: "comment")?.withRenderingMode(.alwaysTemplate))
    private let onSelect: () -> Void
    private let onMoveBegan: () -> Bool
    private let onMove: (CGPoint) -> Void
    private var voiceOver: VoiceOverLocalization {
        VoiceOverLocalization(isVoiceOverEnabled: UIAccessibility.isVoiceOverRunning)
    }
    private var canMove = false
    private var allowsPencilInteraction = true
    private var initialCenter = CGPoint.zero
    private(set) var isMoving = false
    private lazy var openGesture = UITapGestureRecognizer(target: self, action: #selector(openDiscussion))
    private lazy var moveGesture = UIPanGestureRecognizer(target: self, action: #selector(dragMarker(_:)))

    init(onSelect: @escaping () -> Void, onMoveBegan: @escaping () -> Bool, onMove: @escaping (CGPoint) -> Void) {
        self.onSelect = onSelect
        self.onMoveBegan = onMoveBegan
        self.onMove = onMove
        super.init(frame: .zero)
        // 시트·팝오버가 올라와도 작성자의 참여자 색을 회색으로 보정하지 않는다.
        tintAdjustmentMode = .normal
        icon.tintAdjustmentMode = .normal
        icon.contentMode = .scaleAspectFit
        addSubview(icon)
        accessibilityLabel = voiceOver("reading.discussion.open", "대화의 장 열기")
        moveGesture.maximumNumberOfTouches = 1
        moveGesture.delegate = self
        addGestureRecognizer(moveGesture)
        // 작은 손 움직임을 책장 넘김으로 처리하기 전에 아이콘 탭인지 먼저 판별한다.
        // 내 아이콘의 위치 이동은 탭보다 우선하며, 남의 아이콘도 동일하게 탭을 보호한다.
        openGesture.delegate = self
        openGesture.require(toFail: moveGesture)
        addGestureRecognizer(openGesture)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(selected: Bool, color: UIColor, canMove: Bool, allowsPencilInteraction: Bool) {
        self.canMove = canMove
        self.allowsPencilInteraction = allowsPencilInteraction
        if moveGesture.isEnabled != canMove { moveGesture.isEnabled = canMove }
        isSelected = selected
        icon.tintColor = color
        accessibilityLabel = voiceOver("reading.discussion.open", "대화의 장 열기")
        accessibilityValue = selected ? voiceOver("reading.discussion.selected", "선택됨") : ""
        accessibilityHint = canMove
            ? voiceOver("reading.discussion.moveHint", "탭하면 대화를 열고, 드래그하면 위치를 이동합니다.")
            : voiceOver("reading.discussion.openHint", "탭하면 대화를 엽니다.")
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        // 아이콘 탭을 먼저 판별하되, Pencil 터치는 shouldReceive에서 제외해 필기를 방해하지 않는다.
        if gestureRecognizer === openGesture, otherGestureRecognizer is UIPanGestureRecognizer,
           let ancestor = otherGestureRecognizer.view, ancestor !== self, isDescendant(of: ancestor) {
            return true
        }
        return ReadingAnnotationGesturePriority.prefersEditing(gestureRecognizer, over: otherGestureRecognizer)
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === moveGesture { return canMove && superview?.bounds.isEmpty == false }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        // 펜·지우개에서 Pencil로 아이콘을 건드려도 대화를 열지 않고 필기를 계속한다.
        guard allowsPencilInteraction || touch.type == .direct else { return false }
        return super.beginTracking(touch, with: event)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        allowsPencilInteraction || touch.type == .direct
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

    /// 음성 메모처럼 페이지가 작게 표시되면 아이콘도 함께 줄인다.
    /// - 페이지가 기준 크기 이상(iPad)일 때는 기존 66pt 영역·30pt 아이콘을 유지한다.
    /// - 보이는 아이콘만 줄이고, 누르는 영역은 화면 기준 44pt 이상으로 둔다.
    func place(at position: CGPoint, pageSize: CGSize, displayScale: CGFloat) {
        let scale = max(displayScale, 0.01)
        let iconScale = min(scale, 1)
        let size = CGSize(width: pageSize.width * scale, height: pageSize.height * scale)
        // 화면 기준 크기
        let hitSide = max(Layout.hitSide * iconScale, Layout.minimumHitSide)
        let iconSide = Layout.iconSide * iconScale
        let half = hitSide / 2
        let anchor = CGPoint(x: min(max(position.x * size.width, half), max(size.width - half, half)),
                             y: min(max(position.y * size.height, half), max(size.height - half, half)))
        // 이 뷰는 페이지 좌표계(표시 배율이 적용되는 캔버스) 안에 있으므로 화면 크기를 배율로 나눠 배치한다.
        transform = .identity
        bounds = CGRect(x: 0, y: 0, width: hitSide / scale, height: hitSide / scale)
        center = CGPoint(x: anchor.x / scale, y: anchor.y / scale)
        let iconInPage = iconSide / scale
        icon.frame = CGRect(x: (bounds.width - iconInPage) / 2, y: (bounds.height - iconInPage) / 2,
                            width: iconInPage, height: iconInPage)
    }

    private enum Layout {
        static let hitSide: CGFloat = 66
        static let iconSide: CGFloat = 30
        static let minimumHitSide: CGFloat = 44
    }

    override func accessibilityActivate() -> Bool {
        guard isEnabled else { return false }
        onSelect()
        return true
    }

    @objc private func openDiscussion() { onSelect() }
}
