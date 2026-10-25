import Foundation

/// EPUB 본문 뒤에 소감 한 쪽을 더하고, 본문과 같은 홀수·짝수 펼침 규칙을 적용한다.
nonisolated struct ReadingPageSequence {
    let contentPageCount: Int

    var totalPageCount: Int { contentPageCount > 0 ? contentPageCount + 1 : 0 }

    var reflectionPageIndex: Int { contentPageCount }

    func isReflection(at index: Int) -> Bool {
        contentPageCount > 0 && index == reflectionPageIndex
    }

    /// 가로의 마지막 펼침에는 본문과 소감이 함께 표시될 수도 있다.
    func visibleRange(containing page: Int, displaysTwoPages: Bool) -> Range<Int> {
        guard page > 0, page <= totalPageCount else { return 0..<0 }
        let index = page - 1
        let start = displaysTwoPages ? index - index % 2 : index
        return start..<min(start + (displaysTwoPages ? 2 : 1), totalPageCount)
    }
}
