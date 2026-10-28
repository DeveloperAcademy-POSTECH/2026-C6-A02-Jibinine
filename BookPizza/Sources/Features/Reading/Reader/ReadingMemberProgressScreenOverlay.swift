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

final class ReadingMemberProgressScreenView: UIView {
    private let leftCorner = ReadingMemberProgressCornerView()
    private let rightCorner = ReadingMemberProgressCornerView()
    private var leftMarkers: [ReadingMemberProgressMarker] = []
    private var rightMarkers: [ReadingMemberProgressMarker] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        [leftCorner, rightCorner].forEach { corner in
            addSubview(corner)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setMarkers(left: [ReadingMemberProgressMarker], right: [ReadingMemberProgressMarker]) {
        guard leftMarkers != left || rightMarkers != right else { return }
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
}
