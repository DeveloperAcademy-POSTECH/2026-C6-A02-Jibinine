//
//  BookGridMetrics.swift
//  BookPizza
//

import SwiftUI

/// 좁은 화면(아이폰·작은 창)에서 책 카드 열 수와 너비를 정한다.
/// - 책장과 위시리스트가 같은 크기의 책 카드를 보여주도록 공통으로 사용
struct BookGridMetrics {
    let count: Int
    let spacing: CGFloat
    let cardWidth: CGFloat

    init(
        availableWidth: CGFloat,
        usesCompactLayout: Bool,
        isDuoDevice: Bool,
        horizontalSizeClass: UserInterfaceSizeClass?,
        dynamicTypeSize: DynamicTypeSize
    ) {
        let isCompactDuo = isDuoDevice && horizontalSizeClass == .compact
        let isExpandedDuo = AppLayout.isPhone && isDuoDevice && horizontalSizeClass == .regular
        let minimumColumns = dynamicTypeSize.isAccessibilitySize ? 2 : 4
        let preferredWidth: CGFloat = isExpandedDuo || dynamicTypeSize.isAccessibilitySize ? 160 : 90
        let spacing: CGFloat = isExpandedDuo ? 16 : (usesCompactLayout ? 8 : Self.regularSpacing)

        let count: Int
        if isCompactDuo && !dynamicTypeSize.isAccessibilitySize {
            count = 3
        } else if isExpandedDuo {
            // 펼친 화면은 7열로 표시하고, 접근성 큰 글씨에서는 열 수를 줄인다.
            count = dynamicTypeSize.isAccessibilitySize
                ? max(minimumColumns, Int((availableWidth + spacing) / (preferredWidth + spacing)))
                : 7
        } else {
            count = max(minimumColumns, Int(availableWidth / preferredWidth))
        }

        self.count = count
        self.spacing = spacing
        cardWidth = max(1, (availableWidth - CGFloat(count - 1) * spacing) / CGFloat(count))
    }

    /// 넓은 화면의 적응형 그리드 열 간격
    static let regularSpacing: CGFloat = 13.5
}
