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

    struct Adjustment {
        let offsetY: CGFloat
        let topInset: CGFloat
        let bottomInset: CGFloat
    }

    /// 키보드는 스크롤 화면 좌표, 입력 영역은 이동 전 콘텐츠 좌표로 전달한다.
    static func adjustment(inputRect: CGRect, caretRect: CGRect, keyboardRect: CGRect,
                           viewport: CGSize, originalOffset: CGPoint, contentHeight: CGFloat,
                           topInset: CGFloat, bottomInset: CGFloat) -> Adjustment {
        let original = Adjustment(offsetY: originalOffset.y, topInset: topInset, bottomInset: bottomInset)
        let keyboard = CGRect(origin: .zero, size: viewport).intersection(keyboardRect)
        guard !keyboard.isNull, keyboard.width > 0, keyboard.height > 0,
              !inputRect.isEmpty, !caretRect.isEmpty else { return original }

        if keyboardRect.maxY >= viewport.height - 1, keyboard.width >= viewport.width - 1 {
            let bottom = bottomInset + viewport.height - keyboard.minY + margin
            return Adjustment(offsetY: offsetY(
                inputRect: inputRect, caretRect: caretRect, visibleHeight: keyboard.minY,
                originalOffsetY: originalOffset.y, contentHeight: contentHeight, viewportHeight: viewport.height,
                topInset: topInset, bottomInset: bottom
            ), topInset: topInset, bottomInset: bottom)
        }

        // 떠 있는 키보드는 원래 위치에서 실제로 겹칠 때만 피한다.
        // 이미 이동한 위치로 판정하면 회피와 복귀가 반복되므로 baseline을 사용한다.
        let fitsAbove = inputRect.height + margin * 2 <= keyboard.minY
        let fitsBelow = inputRect.height + margin * 2 <= viewport.height - keyboard.maxY
        let target = fitsAbove || fitsBelow ? inputRect : caretRect
        let originalRect = target.offsetBy(dx: -originalOffset.x, dy: -originalOffset.y)
        guard originalRect.insetBy(dx: -margin, dy: -margin).intersects(keyboard) else { return original }

        var candidates: [CGFloat] = []
        if target.height + margin * 2 <= keyboard.minY {
            candidates.append(max(originalOffset.y, target.maxY + margin - keyboard.minY))
        }
        if target.height + margin * 2 <= viewport.height - keyboard.maxY {
            candidates.append(min(originalOffset.y, target.minY - margin - keyboard.maxY))
        }
        guard let offset = candidates.min(by: { abs($0 - originalOffset.y) < abs($1 - originalOffset.y) }) else {
            return original
        }
        // 아래쪽 빈 공간을 이용할 때도 캔버스 크기 대신 임시 스크롤 여백으로 이동한다.
        return Adjustment(offsetY: offset, topInset: max(topInset, -offset),
                          bottomInset: max(bottomInset, offset + viewport.height - contentHeight))
    }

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
