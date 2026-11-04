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
    let title: String
    let items: Items

    private let emptyContent: EmptyContent
    private let rowContent: (Items.Element) -> RowContent

    init(
        title: String,
        items: Items,
        @ViewBuilder emptyContent: () -> EmptyContent,
        @ViewBuilder rowContent: @escaping (Items.Element) -> RowContent
    ) {
        self.title = title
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
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, ReviewListLayoutMetrics.horizontalPadding)

            if items.isEmpty {
                emptyContent
            } else {
                ScrollView {
                    LazyVStack(spacing: ReviewListLayoutMetrics.cardSpacing) {
                        ForEach(items) { item in
                            rowContent(item)
                        }
                    }
                    .padding(.horizontal, ReviewListLayoutMetrics.horizontalPadding)
                    .padding(.bottom, 32)
                }
            }
        }
        .padding(.top, ReviewListLayoutMetrics.topPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.surfaceCanvas)
    }
}

private enum ReviewListLayoutMetrics {
    static var horizontalPadding: CGFloat { AppLayout.horizontalPadding }
    static var topPadding: CGFloat { AppLayout.contentTopPadding(iPad: 24) }
    static let titleSpacing: CGFloat = 32
    static let displayTracking: CGFloat = -0.56
    static let cardSpacing: CGFloat = 12
}
