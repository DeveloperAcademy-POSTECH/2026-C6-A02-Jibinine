//
//  ReviewListLayout.swift
//  BookPizza
//

import SwiftUI

/// 리뷰 전체보기 화면의 제목, 여백, 빈 상태 및 카드 목록 배치를 공통으로 제공
struct ReviewListLayout<Items, EmptyContent, RowContent>: View
where
    Items: RandomAccessCollection,
    Items.Element: Identifiable,
    EmptyContent: View,
    RowContent: View
{
    @Environment(\.appWindowLayout) private var windowLayout
    let title: String
    private let accessibilityTitle: String?
    let items: Items

    private let emptyContent: EmptyContent
    private let rowContent: (Items.Element) -> RowContent

    init(
        title: String,
        accessibilityTitle: String? = nil,
        items: Items,
        @ViewBuilder emptyContent: () -> EmptyContent,
        @ViewBuilder rowContent: @escaping (Items.Element) -> RowContent
    ) {
        self.title = title
        self.accessibilityTitle = accessibilityTitle
        self.items = items
        self.emptyContent = emptyContent()
        self.rowContent = rowContent
    }

    var body: some View {
        VStack(alignment: .leading, spacing: ReviewListLayoutMetrics.titleSpacing) {
            Text(title)
                .font(Font.Pretendard.display)
                .tracking(ReviewListLayoutMetrics.displayTracking)
                .foregroundStyle(Color.textPrimary)
                .accessibilityLabel(accessibilityTitle ?? "", isEnabled: accessibilityTitle != nil)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, windowLayout.horizontalPadding)

            if items.isEmpty {
                emptyContent
            } else {
                ScrollView {
                    LazyVStack(spacing: ReviewListLayoutMetrics.cardSpacing) {
                        ForEach(items) { item in
                            rowContent(item)
                        }
                    }
                    .padding(.horizontal, windowLayout.horizontalPadding)
                    .padding(.bottom, 32)
                }
            }
        }
        .padding(.top, windowLayout.contentTopPadding(iPad: 24))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.surfaceCanvas)
    }
}

private enum ReviewListLayoutMetrics {
    static let titleSpacing: CGFloat = 32
    static let displayTracking: CGFloat = -0.56
    static let cardSpacing: CGFloat = 12
}
