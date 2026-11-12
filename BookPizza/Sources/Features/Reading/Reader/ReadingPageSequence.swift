import Foundation

/// 하나의 EPUB 문서로 일반 독서와 미리보기의 제공 범위를 구분한다.
nonisolated enum EPUBReaderMode {
    case reading
    case preview
}

/// EPUB 본문 뒤에 소감 한 쪽을 더하고, 본문과 같은 홀수·짝수 펼침 규칙을 적용한다.
nonisolated struct ReadingPageSequence {
    /// 미리보기 최대 쪽수. 짝수라 두 쪽 펼침에서도 마지막 펼침이 한 쪽만 남지 않는다.
    static let previewPageLimit = 8

    let mode: EPUBReaderMode
    let contentPageCount: Int

    init(contentPageCount: Int, mode: EPUBReaderMode = .reading) {
        self.mode = mode
        self.contentPageCount = switch mode {
        case .reading: contentPageCount
        case .preview: min(contentPageCount, Self.previewPageLimit)
        }
    }

    var totalPageCount: Int {
        guard contentPageCount > 0 else { return 0 }
        return mode == .reading ? contentPageCount + 1 : contentPageCount
    }

    var reflectionPageIndex: Int { contentPageCount }

    func isReflection(at index: Int) -> Bool {
        mode == .reading && contentPageCount > 0 && index == reflectionPageIndex
    }

    /// 가로의 마지막 펼침에는 본문과 소감이 함께 표시될 수도 있다.
    func visibleRange(containing page: Int, displaysTwoPages: Bool) -> Range<Int> {
        guard page > 0, page <= totalPageCount else { return 0..<0 }
        let index = page - 1
        let start = displaysTwoPages ? index - index % 2 : index
        return start..<min(start + (displaysTwoPages ? 2 : 1), totalPageCount)
    }
}
