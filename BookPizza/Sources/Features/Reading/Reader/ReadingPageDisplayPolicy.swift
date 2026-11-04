import CoreGraphics

/// iPhone은 회전해도 한 쪽을 유지하고, iPad는 넓은 창에서 두 쪽을 표시한다.
enum ReadingPageDisplayPolicy {
    static func displaysTwoPages(in size: CGSize) -> Bool {
        !AppLayout.isPhone && size.width > size.height
    }
}
