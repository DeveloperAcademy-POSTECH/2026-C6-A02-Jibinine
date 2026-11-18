import CoreGraphics

/// 화면 확대 배율만 관리한다. EPUB 페이지 크기나 저장된 필기 좌표는 바꾸지 않는다.
nonisolated enum ReadingZoomPolicy {
    static let minimumScale: CGFloat = 1
    static let maximumScale: CGFloat = 5

    static func isAtMinimum(_ scale: CGFloat) -> Bool {
        abs(scale - minimumScale) < 0.000_001
    }

    static func allowsPageTurning(scale: CGFloat, isZooming: Bool, contentAllowsTurning: Bool) -> Bool {
        contentAllowsTurning && !isZooming && isAtMinimum(scale)
    }
}
