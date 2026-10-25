import CoreGraphics

/// 화면 확대 배율만 관리한다. EPUB 페이지 크기나 저장된 필기 좌표는 바꾸지 않는다.
nonisolated enum ReadingZoomPolicy {
    static let minimumScale: CGFloat = 1
    static let maximumScale: CGFloat = 5

    static func isAtMinimum(_ scale: CGFloat) -> Bool {
        abs(scale - minimumScale) < 0.000_001
    }

    static func clampedScale(_ scale: CGFloat) -> CGFloat {
        guard scale.isFinite else { return minimumScale }
        return min(max(scale, minimumScale), maximumScale)
    }

    /// 핀치 시작 때 잡은 지점이 손가락 사이에 남도록 확대 후 스크롤 위치를 계산한다.
    static func contentOffset(anchor: CGPoint, fingerLocation: CGPoint, viewport: CGSize, scale: CGFloat) -> CGPoint {
        let scale = clampedScale(scale)
        return CGPoint(
            x: min(max(anchor.x * scale - fingerLocation.x, 0), max(viewport.width * (scale - 1), 0)),
            y: min(max(anchor.y * scale - fingerLocation.y, 0), max(viewport.height * (scale - 1), 0))
        )
    }

    static func allowsPageTurning(scale: CGFloat, isZooming: Bool, contentAllowsTurning: Bool) -> Bool {
        contentAllowsTurning && !isZooming && isAtMinimum(scale)
    }
}
