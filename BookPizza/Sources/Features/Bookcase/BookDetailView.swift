//
//  BookDetailView.swift
//  BookPizza
//

import SwiftUI

/// 책 상세 데이터 상태와 화면 구성 요소의 조립
struct BookDetailView: View {
    @State private var viewModel: BookDetailViewModel

    private let coverAssetName: String?
    let isWishlisted: Bool
    let isWishlistUpdating: Bool
    let showsPreviewAction: Bool
    let onToggleWishlist: () -> Void
    let onStartExchangeReading: () -> Void
    let onPreviewBook: () -> Void
    let onShowAllReviews: ([BookDetailViewModel.ReviewItem]) -> Void

    /// 실제 표지 URL과 Preview 에셋을 분리한 상세 화면 입력 구성
    init(
        viewModel: BookDetailViewModel,
        coverAssetName: String? = nil,
        isWishlisted: Bool,
        isWishlistUpdating: Bool,
        showsPreviewAction: Bool = true,
        onToggleWishlist: @escaping () -> Void,
        onStartExchangeReading: @escaping () -> Void,
        onPreviewBook: @escaping () -> Void,
        onShowAllReviews: @escaping ([BookDetailViewModel.ReviewItem]) -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        self.coverAssetName = coverAssetName
        self.isWishlisted = isWishlisted
        self.isWishlistUpdating = isWishlistUpdating
        self.showsPreviewAction = showsPreviewAction
        self.onToggleWishlist = onToggleWishlist
        self.onStartExchangeReading = onStartExchangeReading
        self.onPreviewBook = onPreviewBook
        self.onShowAllReviews = onShowAllReviews
    }

    var body: some View {
        AppLayoutReader { layout in
            ScrollView {
                VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
                    BookDetailHeaderView(
                        book: viewModel.book,
                        coverAssetName: coverAssetName,
                        averageRating: viewModel.averageRating,
                        reviewCount: viewModel.reviewCount,
                        completedReadingCount: viewModel.completedReadingCount,
                        isGuest: viewModel.isGuest,
                        isWishlisted: isWishlisted,
                        isWishlistUpdating: isWishlistUpdating,
                        showsPreviewAction: showsPreviewAction,
                        onToggleWishlist: onToggleWishlist,
                        onStartExchangeReading: onStartExchangeReading,
                        onPreviewBook: onPreviewBook
                    )

                    BookDescriptionView(summary: viewModel.book.summary)

                    if viewModel.isGuest {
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
                .padding(.horizontal, layout.horizontalPadding)
                .padding(.vertical, layout.usesCompactLayout ? 16 : 32)
            }
        }
        .background(Color.surfaceCanvas)
        .navigationTitle("책 상세보기")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard !viewModel.isGuest else { return }
            await viewModel.loadIfNeeded()
        }
    }
}

private extension BookDetailView {
    enum Layout {
        static let sectionSpacing: CGFloat = 32
    }
}

#Preview {
    @Previewable @State var isWishlisted = true

    let services = AppServices.mock
    let previewBook = Book.mocks[1]
    let viewModel = BookDetailViewModel(
        book: previewBook,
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
            onPreviewBook: {},
            onShowAllReviews: { _ in }
        )
    }
}
