import CoreGraphics

/// 일반 iPhone과 접힌 Duo는 한 쪽을 표시한다.
/// 펼친 Duo는 가로일 때, iPad는 가로이며 두 쪽이 들어갈 너비일 때 두 쪽을 표시한다.
enum ReadingPageDisplayPolicy {
    static func displaysTwoPages(in size: CGSize, isExpandedDuo: Bool = false) -> Bool {
        if AppLayout.isPhone { return isExpandedDuo && size.width > size.height }
        return size.width >= 800 && size.width > size.height
    }
}
