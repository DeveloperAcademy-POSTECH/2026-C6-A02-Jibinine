//
//  BookDetailView.swift
//  BookPizza
//

import SwiftUI

/// 책 상세 데이터 상태와 화면 구성 요소의 조립
struct BookDetailView: View {
    @State private var viewModel: BookDetailViewModel

    private let coverAssetName: String?
    private let isGuest: Bool
    let isWishlisted: Bool
    let isWishlistUpdating: Bool
    let onToggleWishlist: () -> Void
    let onStartExchangeReading: () -> Void
    let onShowAllReviews: ([BookDetailViewModel.ReviewItem]) -> Void

    /// 실제 표지 URL과 Preview 에셋을 분리한 상세 화면 입력 구성
    init(
        viewModel: BookDetailViewModel,
        coverAssetName: String? = nil,
        isGuest: Bool = false,
        isWishlisted: Bool,
        isWishlistUpdating: Bool,
        onToggleWishlist: @escaping () -> Void,
        onStartExchangeReading: @escaping () -> Void,
        onShowAllReviews: @escaping ([BookDetailViewModel.ReviewItem]) -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        self.coverAssetName = coverAssetName
        self.isGuest = isGuest
        self.isWishlisted = isWishlisted
        self.isWishlistUpdating = isWishlistUpdating
        self.onToggleWishlist = onToggleWishlist
        self.onStartExchangeReading = onStartExchangeReading
        self.onShowAllReviews = onShowAllReviews
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
                BookDetailHeaderView(
                    book: viewModel.book,
                    coverAssetName: coverAssetName,
                    averageRating: viewModel.averageRating,
                    reviewCount: viewModel.reviewCount,
                    completedReadingCount: viewModel.completedReadingCount,
                    isWishlisted: isWishlisted,
                    isWishlistUpdating: isWishlistUpdating,
                    onToggleWishlist: onToggleWishlist,
                    onStartExchangeReading: onStartExchangeReading
                )

                BookDescriptionView(summary: viewModel.book.summary)

                if isGuest {
                    GuestBookReviewSectionView {
                        onShowAllReviews([])
                    }
                } else {
                    BookReviewSectionView(
                        reviewItems: viewModel.reviewItems,
                        loadState: viewModel.loadState,
                        onRetry: {
                            await viewModel.retryLoading()
                        },
                        onShowAllReviews: {
                            onShowAllReviews(viewModel.reviewItems)
                        }
                    )
                }
            }
            .padding(.horizontal, Layout.horizontalPadding)
            .padding(.vertical, Layout.verticalPadding)
        }
        .background(Color.surfaceCanvas)
        .navigationTitle("책 상세보기")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard !isGuest else { return }
            await viewModel.loadIfNeeded()
        }
    }
}

private extension BookDetailView {
    enum Layout {
        static let sectionSpacing: CGFloat = 32
        static let horizontalPadding: CGFloat = 32
        static let verticalPadding: CGFloat = 32
    }
}

#Preview {
    @Previewable @State var isWishlisted = true

    let services = AppServices.mock
    let previewBook = Book.mocks[1]
    let viewModel = BookDetailViewModel(
        book: previewBook,
        userID: AppUser.mock.id,
        reviewService: services.review,
        userService: services.user,
        completedReadingCount: 500
    )

    NavigationStack {
        BookDetailView(
            viewModel: viewModel,
            coverAssetName: Book.mockCoverAssetNames[previewBook.id],
            isWishlisted: isWishlisted,
            isWishlistUpdating: false,
            onToggleWishlist: { isWishlisted.toggle() },
            onStartExchangeReading: {},
            onShowAllReviews: { _ in }
        )
    }
}
