import CoreGraphics

/// 일반 iPhone과 접힌 Duo는 한 쪽, 펼친 Duo는 두 쪽을 표시한다.
/// iPad는 기존처럼 창이 가로로 넓을 때 두 쪽을 표시한다.
enum ReadingPageDisplayPolicy {
    static func displaysTwoPages(in size: CGSize, isExpandedDuo: Bool = false) -> Bool {
        if AppLayout.isPhone { return isExpandedDuo }
        return size.width > size.height
    }
}
