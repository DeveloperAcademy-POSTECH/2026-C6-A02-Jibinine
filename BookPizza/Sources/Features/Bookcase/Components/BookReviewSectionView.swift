//
//  BookReviewSectionView.swift
//  BookPizza
//

import SwiftUI

/// 리뷰 조회 상태와 리뷰 카드 목록의 표시 영역
struct BookReviewSectionView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    /// "리뷰 >" 화살표: 기본 14, 제목 글자와 같이 커진다
    @ScaledMetric(relativeTo: .title3) private var chevronSize: CGFloat = Layout.chevronSize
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
                        .font(.system(size: chevronSize, weight: .semibold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(Color.textPrimary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(voiceOver("books.reviews.all", "전체 리뷰 보기"))
            .accessibilityAddTraits(.isHeader)

            reviewContent
        }
    }
}

/// Guest 상세에서 리뷰 대신 로그인 필요 상태를 표시하는 영역
struct GuestBookReviewSectionView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @ScaledMetric(relativeTo: .title3) private var chevronSize: CGFloat = Layout.chevronSize
    let onRequestAuthentication: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
            Button(action: onRequestAuthentication) {
                HStack(spacing: Layout.titleSpacing) {
                    Text("리뷰")
                        .font(Font.Pretendard.title2)

                    Image(systemName: "chevron.right")
                        .font(.system(size: chevronSize, weight: .semibold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(Color.textPrimary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(voiceOver("books.reviews.guest.all", "로그인 후 전체 리뷰 보기"))
            .accessibilityAddTraits(.isHeader)

            Text("로그인 후 이용할 수 있어요.")
                .font(Font.Pretendard.caption)
                .foregroundStyle(Color.textSecondary)
                .accessibilityLabel(voiceOver("books.reviews.guest.message", "리뷰는 로그인 후 이용할 수 있어요."))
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
            VStack(spacing: 8) {
                DoughLoadingIndicator()
                Text("리뷰 불러오는 중")
            }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(voiceOver("books.reviews.loading", "리뷰 불러오는 중"))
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
                    .accessibilityLabel(voiceOver("books.reviews.empty", "등록된 리뷰가 없어요"))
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
                    .accessibilityLabel(voiceOver("books.reviews.failed", "리뷰를 불러오지 못했어요"))
            } description: {
                Text("잠시 후 다시 시도해 주세요")
                    .accessibilityLabel(voiceOver("books.reviews.retryLater", "잠시 후 다시 시도해 주세요"))
            } actions: {
                Button("다시 시도") {
                    Task {
                        await onRetry()
                    }
                }
                .accessibilityLabel(voiceOver("room.list.loading.retry", "다시 시도"))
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
