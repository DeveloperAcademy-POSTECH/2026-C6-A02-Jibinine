import CoreGraphics

/// 일반 iPhone과 접힌 Duo는 한 쪽을 표시한다.
/// 펼친 Duo와 iPad는 창이 가로로 넓을 때만 두 쪽을 표시한다.
enum ReadingPageDisplayPolicy {
    static func displaysTwoPages(in size: CGSize, isExpandedDuo: Bool = false) -> Bool {
        if AppLayout.isPhone && !isExpandedDuo { return false }
        return size.width > size.height
    }
}
