//
//  WishlistBookDetailCover.swift
//  BookPizza
//
//  Created by kosoobin on 10/18/26.
//

import SwiftUI

/// 위시리스트 책을 눌렀을 때 띄울 책 상세 정보
/// - books: 연 순간의 위시리스트를 복사해 둠 (상세에서 하트를 꺼도 좌우 넘기기 목록이 갑자기 줄지 않도록)
struct WishlistBookDetailSelection: Identifiable {
    let id: UUID
    let books: [Book]
    let visibleBookID: Book.ID

    init(books: [Book], initialBookID: Book.ID) {
        id = UUID()
        self.books = books
        visibleBookID = initialBookID
    }

    private init(id: UUID, books: [Book], visibleBookID: Book.ID) {
        self.id = id
        self.books = books
        self.visibleBookID = visibleBookID
    }

    /// 전체 화면 표시 ID는 유지하고 현재 보이는 책만 갱신한다.
    func updatingVisibleBookID(_ bookID: Book.ID) -> Self {
        guard books.contains(where: { $0.id == bookID }) else { return self }
        return Self(id: id, books: books, visibleBookID: bookID)
    }
}

/// 책장과 같은 책 상세(BookDetailPresentationView)를 전체 화면으로 띄우는 modifier
/// - 사용: .wishlistBookDetail(selection: $detailSelection, viewModel: viewModel)
private struct WishlistBookDetailCover: ViewModifier {
    @Environment(SessionStore.self) private var session
    @Binding var selection: WishlistBookDetailSelection?
    @State private var pendingReviewListPresentation: ReviewListPresentation?
    @State private var reviewListPresentation: ReviewListPresentation?
    let viewModel: MyPageViewModel

    func body(content: Content) -> some View {
        content
            .fullScreenCover(
                item: $selection,
                onDismiss: presentPendingReviewListIfNeeded
            ) { selection in
                BookDetailPresentationView(
                    books: selection.books,
                    initialBookID: selection.visibleBookID,
                    userID: session.currentUser?.id ?? "",
                    services: session.services,
                    isWishlisted: { viewModel.isWishlisted($0) },
                    isWishlistUpdating: { viewModel.isUpdatingWishlist($0) },
                    onToggleWishlist: { book in
                        Task { await viewModel.toggleWishlist(book) }
                    },
                    onStartExchangeReading: { _ in },
                    onShowAllReviews: { book, reviewItems in
                        prepareReviewList(for: book, reviewItems: reviewItems)
                    },
                    onVisibleBookChange: updateVisibleBook,
                    onDismiss: { self.selection = nil }
                )
                .myPageFeedbackToast(viewModel)
                .presentationBackground(.clear)
            }
            .fullScreenCover(item: $reviewListPresentation) { presentation in
                NavigationStack {
                    BookReviewListView(reviewItems: presentation.reviewItems)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button { reviewListPresentation = nil } label: {
                                    Image(systemName: "chevron.left")
                                }
                                .accessibilityLabel("마이페이지로 돌아가기")
                            }
                        }
                }
            }
    }

    /// 상세 화면의 수평 페이징과 선택 상태를 동기화한다.
    private func updateVisibleBook(_ bookID: Book.ID) {
        selection = selection?.updatingVisibleBookID(bookID)
    }

    /// 리뷰 정보를 보관하고 먼저 책 상세를 닫는다.
    private func prepareReviewList(
        for book: Book,
        reviewItems: [BookDetailViewModel.ReviewItem]
    ) {
        pendingReviewListPresentation = ReviewListPresentation(
            bookID: book.id,
            reviewItems: reviewItems
        )
        selection = nil
    }

    /// 책 상세가 완전히 닫힌 뒤 리뷰 전체보기를 연다.
    private func presentPendingReviewListIfNeeded() {
        guard let pendingReviewListPresentation else { return }
        self.pendingReviewListPresentation = nil
        reviewListPresentation = pendingReviewListPresentation
    }

    private struct ReviewListPresentation: Identifiable {
        let bookID: Book.ID
        let reviewItems: [BookDetailViewModel.ReviewItem]

        var id: Book.ID { bookID }
    }
}

extension View {
    func wishlistBookDetail(
        selection: Binding<WishlistBookDetailSelection?>,
        viewModel: MyPageViewModel
    ) -> some View {
        modifier(WishlistBookDetailCover(selection: selection, viewModel: viewModel))
    }
}
