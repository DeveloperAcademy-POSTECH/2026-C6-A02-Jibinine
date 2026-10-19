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
    let books: [Book]
    let initialBookID: Book.ID

    var id: Book.ID { initialBookID }
}

/// 책장과 같은 책 상세(BookDetailPresentationView)를 전체 화면으로 띄우는 modifier
/// - 사용: .wishlistBookDetail(selection: $detailSelection, viewModel: viewModel)
private struct WishlistBookDetailCover: ViewModifier {
    @Environment(SessionStore.self) private var session
    @Binding var selection: WishlistBookDetailSelection?
    let viewModel: MyPageViewModel

    func body(content: Content) -> some View {
        content
            .fullScreenCover(item: $selection) { selection in
                BookDetailPresentationView(
                    books: selection.books,
                    initialBookID: selection.initialBookID,
                    userID: session.currentUser?.id ?? "",
                    services: session.services,
                    isWishlisted: { viewModel.isWishlisted($0) },
                    isWishlistUpdating: { viewModel.isUpdatingWishlist($0) },
                    onToggleWishlist: { book in
                        Task { await viewModel.toggleWishlist(book) }
                    },
                    // 책장에서도 아직 연결 전인 동작
                    onStartExchangeReading: { _ in },
                    onShowAllReviews: { _ in },
                    onVisibleBookChange: { _ in },
                    onDismiss: { self.selection = nil }
                )
                .myPageFeedbackToast(viewModel)
                .presentationBackground(.clear)
            }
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
