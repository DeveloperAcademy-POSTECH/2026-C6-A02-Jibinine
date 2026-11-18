//
//  BookReviewListView.swift
//  BookPizza
//

import SwiftUI

/// 선택한 책에 등록된 리뷰 전체보기
struct BookReviewListView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.voiceOverLocalization) private var voiceOver

    let reviewItems: [BookDetailViewModel.ReviewItem]

    var body: some View {
        ReviewListLayout(
            title: String(localized: "리뷰 전체보기"),
            accessibilityTitle: voiceOver("books.reviews.title", "리뷰 전체보기"),
            items: reviewItems
        ) {
            emptyContent
        } rowContent: { item in
            BookReviewCardView(
                review: item.review,
                authorNickname: item.authorNickname
            )
        }
        .deferRoomJoinPushNavigation()
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button {
                    dismiss()
                } label: {
                    Image("x")
                        .renderingMode(.template)
                }
                .accessibilityLabel(voiceOver("creation.close", "닫기"))
            }
        }
    }
}

private extension BookReviewListView {
    var emptyContent: some View {
        VStack(spacing: Layout.emptyContentSpacing) {
            Image("pizza-star-broken")
                .resizable()
                .scaledToFit()
                .frame(width: Layout.emptyImageSize, height: Layout.emptyImageSize)
                .accessibilityHidden(true)

            Text("등록된 리뷰가 없어요.")
                .font(Font.Pretendard.body)
                .foregroundStyle(Color.textSecondary)
                .multilineTextAlignment(.center)
                .accessibilityLabel(voiceOver("books.reviews.empty", "등록된 리뷰가 없어요"))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    enum Layout {
        static let emptyContentSpacing: CGFloat = 12
        static let emptyImageSize: CGFloat = 87
    }
}

#Preview("데이터 있음") {
    let reviewItems = Review.mocks.map { review in
        BookDetailViewModel.ReviewItem(
            review: review,
            authorNickname: AppUser.mocks.first(where: { $0.id == review.userId })?.nickname
        )
    }

    NavigationStack {
        BookReviewListView(reviewItems: reviewItems)
    }
}

#Preview("비어 있음") {
    NavigationStack {
        BookReviewListView(reviewItems: [])
    }
}
