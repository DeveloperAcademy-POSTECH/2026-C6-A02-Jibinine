//
//  ReadingTextKeyboardLayout.swift
//  BookPizza
//
//  Created by JISEOK SONG on 11/4/26.
//

import CoreGraphics

/// 책·메모의 크기를 바꾸지 않고 입력 영역을 드러낼 스크롤 위치를 계산한다.
nonisolated enum ReadingTextKeyboardLayout {
    static let margin: CGFloat = 16

    /// rect는 현재 이동량을 포함하지 않는 스크롤 콘텐츠 좌표다.
    /// 상자 전체가 들어가지 않으면 현재 커서가 있는 줄을 우선한다.
    static func offsetY(inputRect: CGRect, caretRect: CGRect, visibleHeight: CGFloat,
                        originalOffsetY: CGFloat, contentHeight: CGFloat, viewportHeight: CGFloat,
                        topInset: CGFloat, bottomInset: CGFloat) -> CGFloat {
        let minimum = -topInset
        let maximum = max(minimum, contentHeight - viewportHeight + bottomInset)
        let original = min(max(originalOffsetY, minimum), maximum)
        guard visibleHeight > margin * 2, !inputRect.isEmpty, !caretRect.isEmpty else { return original }
        let target = inputRect.height + margin * 2 <= visibleHeight ? inputRect : caretRect
        let neededForBottom = target.maxY + margin - visibleHeight
        let allowedByTop = target.minY - margin
        return min(max(min(max(original, neededForBottom), allowedByTop), minimum), maximum)
    }
}
