import UIKit
#if DEBUG
import SwiftUI
#endif

struct ReadingMemberProgressMarker: Equatable {
    let id: String
    let character: RoomCardCharacter
    let nickname: String
}

#if DEBUG
#Preview("접힌 모서리 · 캐릭터 크기") {
    ZStack {
        Color.white.ignoresSafeArea()
        VStack(alignment: .leading, spacing: 24) {
            Text("읽는 중")
                .font(.headline)
            Text("책을 함께 읽으며 서로의 생각을 나눕니다.\n마지막으로 읽은 쪽에는 멤버의 캐릭터가 표시됩니다.")
                .font(.body)
            Spacer()
            Text("188 / 189")
                .frame(maxWidth: .infinity)
                .foregroundStyle(.secondary)
                .padding(.bottom, 24)
        }
        .padding(32)
        ReadingMemberProgressScreenOverlay(
            left: [],
            right: [ReadingMemberProgressMarker(id: "preview", character: .tomato, nickname: "토미")]
        )
        .ignoresSafeArea()
    }
}
#endif

/// 페이지의 바깥쪽 아래 모서리에 붙는 멤버 진도 표시.
final class ReadingMemberProgressCornerView: UIView {
    // 에셋 원본의 가로세로 비율을 유지해 접힌 곡선이 찌그러지지 않게 한다.
    static let foldAspectRatio: CGFloat = 500.0 / 386.0
    var onSelect: ((ReadingMemberProgressMarker, UIView) -> Void)?
    private var markers: [ReadingMemberProgressMarker] = []
    private var mirrored = false
    private var buttons: [UIButton] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setMarkers(_ markers: [ReadingMemberProgressMarker], mirrored: Bool) {
        guard self.markers != markers || self.mirrored != mirrored else { return }
        self.markers = markers
        self.mirrored = mirrored
        buttons.forEach { $0.removeFromSuperview() }
        buttons = markers.enumerated().map { index, marker in
            let button = UIButton(type: .custom)
            button.tag = index
            button.setImage(UIImage(named: marker.character.assetName)?.withRenderingMode(.alwaysOriginal),
                            for: .normal)
            button.imageView?.contentMode = .scaleAspectFit
            button.accessibilityLabel = "\(marker.nickname)의 읽은 페이지"
            button.addTarget(self, action: #selector(selectMember(_:)), for: .touchUpInside)
            addSubview(button)
            return button
        }
        setNeedsLayout()
        setNeedsDisplay()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = bounds.height
        let foldWidth = size * Self.foldAspectRatio
        let step = size * 45 / 80
        let buttonSize = size * 0.3
        for (index, button) in buttons.enumerated() {
            let foldX = mirrored ? CGFloat(index) * step : bounds.width - foldWidth - CGFloat(index) * step
            let buttonX = mirrored ? foldX + foldWidth * 0.74 - buttonSize : foldX + foldWidth * 0.33
            button.frame = CGRect(x: buttonX, y: size * 0.3, width: buttonSize, height: buttonSize)
        }
    }

    // 버튼 밖의 종이는 본문 터치와 페이지 넘김에 그대로 전달한다.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        buttons.contains { !$0.isHidden && $0.frame.contains(point) }
    }

    @objc private func selectMember(_ sender: UIButton) {
        guard markers.indices.contains(sender.tag) else { return }
        onSelect?(markers[sender.tag], sender)
    }

    override func draw(_ rect: CGRect) {
        guard !markers.isEmpty, let context = UIGraphicsGetCurrentContext(),
              let fold = UIImage(named: "reading-page-fold") else { return }
        let size = bounds.height
        let foldWidth = size * Self.foldAspectRatio
        let step = size * 45 / 80

        for index in markers.indices.reversed() {
            let x = mirrored ? CGFloat(index) * step : bounds.width - foldWidth - CGFloat(index) * step
            context.saveGState()
            context.translateBy(x: x, y: 0)
            if mirrored {
                context.translateBy(x: foldWidth, y: 0)
                context.scaleBy(x: -1, y: 1)
            }

            // 에셋의 접힌 곡선 뒤에서 페이지 끝까지 검은 영역을 채운다.
            let behind = UIBezierPath()
            behind.move(to: CGPoint(x: 0, y: size))
            behind.addCurve(to: CGPoint(x: foldWidth, y: 0),
                            controlPoint1: CGPoint(x: foldWidth * 0.38, y: size * 0.83),
                            controlPoint2: CGPoint(x: foldWidth * 0.82, y: size * 0.38))
            behind.addLine(to: CGPoint(x: foldWidth, y: size))
            behind.close()
            UIColor.black.setFill()
            behind.fill()
            fold.draw(in: CGRect(x: 0, y: 0, width: foldWidth, height: size))
            context.restoreGState()
        }
    }
}
