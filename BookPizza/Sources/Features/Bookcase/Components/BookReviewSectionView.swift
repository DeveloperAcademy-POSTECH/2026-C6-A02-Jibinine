//
//  BookReviewSectionView.swift
//  BookPizza
//

import SwiftUI

/// 리뷰 조회 상태와 리뷰 카드 목록의 표시 영역
struct BookReviewSectionView: View {
    let reviewItems: [BookDetailViewModel.ReviewItem]
    let loadState: BookDetailViewModel.LoadState
    let onRetry: () async -> Void
    let onShowAllReviews: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
            Button(action: onShowAllReviews) {
                HStack(spacing: Layout.titleSpacing) {
                    Text("리뷰")
                        .font(Font.Pretendard.title2)

                    Image(systemName: "chevron.right")
                        .font(.system(size: Layout.chevronSize, weight: .semibold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(Color.textPrimary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("전체 리뷰 보기")
            .accessibilityAddTraits(.isHeader)

            reviewContent
        }
    }
}

/// Guest 상세에서 리뷰 대신 로그인 필요 상태를 표시하는 영역
struct GuestBookReviewSectionView: View {
    let onRequestAuthentication: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
            Button(action: onRequestAuthentication) {
                HStack(spacing: Layout.titleSpacing) {
                    Text("리뷰")
                        .font(Font.Pretendard.title2)

                    Image(systemName: "chevron.right")
                        .font(.system(size: Layout.chevronSize, weight: .semibold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(Color.textPrimary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("로그인 후 전체 리뷰 보기")
            .accessibilityAddTraits(.isHeader)

            Text("로그인 후 이용할 수 있어요.")
                .font(Font.Pretendard.caption)
                .foregroundStyle(Color.textSecondary)
                .accessibilityLabel("리뷰는 로그인 후 이용할 수 있어요.")
                .frame(maxWidth: .infinity, minHeight: Layout.messageHeight)
                .background(
                    Color.surfaceCard,
                    in: .rect(cornerRadius: Layout.cardCornerRadius)
                )
        }
    }
}

private extension GuestBookReviewSectionView {
    enum Layout {
        static let sectionSpacing: CGFloat = 12
        static let titleSpacing: CGFloat = 8
        static let chevronSize: CGFloat = 14
        static let messageHeight: CGFloat = 80
        static let cardCornerRadius: CGFloat = 16
    }
}

private extension BookReviewSectionView {
    /// 리뷰 조회 상태별 콘텐츠
    @ViewBuilder
    var reviewContent: some View {
        switch loadState {
        case .idle, .loading:
            ProgressView("리뷰 불러오는 중")
                .frame(maxWidth: .infinity, minHeight: Layout.stateMinimumHeight)

        case .loaded:
            if reviewItems.isEmpty {
                Text("등록된 리뷰가 없어요.")
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textSecondary)
                    .frame(
                        maxWidth: .infinity,
                        minHeight: Layout.emptyStateHeight
                    )
                    .background(
                        Color.surfaceCard,
                        in: .rect(cornerRadius: Layout.cardCornerRadius)
                    )
                    .accessibilityLabel("등록된 리뷰가 없어요")
            } else {
                LazyVStack(spacing: Layout.cardSpacing) {
                    ForEach(reviewItems) { item in
                        BookReviewCardView(
                            review: item.review,
                            authorNickname: item.authorNickname
                        )
                    }
                }
            }

        case .failed:
            ContentUnavailableView {
                Label("리뷰를 불러오지 못했어요", systemImage: "exclamationmark.triangle")
            } description: {
                Text("잠시 후 다시 시도해 주세요")
            } actions: {
                Button("다시 시도") {
                    Task {
                        await onRetry()
                    }
                }
            }
        }
    }

    enum Layout {
        static let sectionSpacing: CGFloat = 12
        static let titleSpacing: CGFloat = 8
        static let chevronSize: CGFloat = 14
        static let cardSpacing: CGFloat = 16
        static let stateMinimumHeight: CGFloat = 120
        static let emptyStateHeight: CGFloat = 80
        static let cardCornerRadius: CGFloat = 16
    }
}

#Preview {
    let reviewItems = Review.mocks.map { review in
        BookDetailViewModel.ReviewItem(
            review: review,
            authorNickname: AppUser.mocks.first(where: { $0.id == review.userId })?.nickname
                ?? "알 수 없음"
        )
    }

    BookReviewSectionView(
        reviewItems: reviewItems,
        loadState: .loaded,
        onRetry: {},
        onShowAllReviews: {}
    )
    .padding(32)
    .background(Color.surfaceCanvas)
}

#Preview("Guest") {
    GuestBookReviewSectionView(onRequestAuthentication: {})
        .padding(32)
        .background(Color.surfaceCanvas)
}
