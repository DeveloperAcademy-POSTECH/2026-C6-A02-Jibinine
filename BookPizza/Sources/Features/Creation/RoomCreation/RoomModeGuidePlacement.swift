import CoreGraphics

/// 물음표 위·아래의 실제 여유 공간으로 안내 위치와 최대 높이를 결정한다.
nonisolated struct RoomModeGuidePlacement {
    let frame: CGRect
    let opensAbove: Bool

    init(anchor: CGRect, container: CGSize, preferredSize: CGSize, centersHorizontally: Bool) {
        let margin: CGFloat = 8
        let gap: CGFloat = 8
        guard container.width > margin * 2, container.height > margin * 2 else {
            frame = .zero
            opensAbove = false
            return
        }
        let bottom = max(margin, container.height - margin)
        let aboveBottom = min(bottom, max(margin, anchor.minY - gap))
        let belowTop = min(bottom, max(margin, anchor.maxY + gap))
        let aboveSpace = max(0, aboveBottom - margin)
        let belowSpace = max(0, bottom - belowTop)
        opensAbove = preferredSize.height > belowSpace
            && (preferredSize.height <= aboveSpace || aboveSpace > belowSpace)

        let availableHeight = opensAbove ? aboveSpace : belowSpace
        let height = min(max(0, preferredSize.height), availableHeight)
        let width = min(max(0, preferredSize.width), max(0, container.width - margin * 2))
        let centerX = centersHorizontally ? container.width / 2 : anchor.midX
        let x = min(max(margin, centerX - width / 2), max(margin, container.width - margin - width))
        frame = CGRect(x: x, y: opensAbove ? aboveBottom - height : belowTop,
                       width: width, height: height)
    }
}
