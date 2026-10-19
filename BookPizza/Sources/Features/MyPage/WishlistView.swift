//
//  WishlistView.swift
//  BookPizza
//
//  Created by kosoobin on 10/18/26.
//

import SwiftUI

/// 책 위시리스트 전체보기
/// - 마이페이지와 같은 MyPageViewModel을 넘겨받아 사용 (여기서 하트를 빼면 마이페이지에도 바로 반영)
struct WishlistView: View {
    @Environment(\.selectTab) private var selectTab
    let viewModel: MyPageViewModel
    @State private var detailSelection: WishlistBookDetailSelection?

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.titleSpacing) {
            Text("책 위시리스트")
                .font(Font.Pretendard.display)
                .tracking(Layout.displayTracking)
                .foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, Layout.horizontalPadding)

            if viewModel.wishlistBooks.isEmpty {
                MyPageEmptyMessageView(message: "위시리스트가 비어 있어요.", imageName: "pizza-heart-broken")
            } else {
                bookGrid
            }
        }
        .padding(.top, Layout.topPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.surfaceCanvas)
        .safeAreaInset(edge: .bottom) {
            if viewModel.wishlistBooks.isEmpty {
                Button("책 살펴보기") {
                    selectTab(.bookcase)
                }
                .buttonStyle(.primary)
                .padding(.horizontal, Layout.horizontalPadding)
                .padding(.bottom, Layout.bottomButtonPadding)
            }
        }
        .myPageFeedbackToast(viewModel)
        .wishlistBookDetail(selection: $detailSelection, viewModel: viewModel)
    }

    /// 책 카드 그리드 (마이페이지와 같은 .wishlist 카드, 화면 너비에 맞춰 열 개수 자동)
    private var bookGrid: some View {
        ScrollView {
            LazyVGrid(columns: Layout.columns, alignment: .leading, spacing: Layout.rowSpacing) {
                ForEach(viewModel.wishlistBooks) { book in
                    BookCardView(
                        book: book,
                        coverAssetName: Book.mockCoverAssetNames[book.id],
                        isWishlisted: true,
                        isWishlistUpdating: viewModel.isUpdatingWishlist(book),
                        presentation: .wishlist,
                        onSelect: {
                            detailSelection = WishlistBookDetailSelection(
                                books: viewModel.wishlistBooks,
                                initialBookID: book.id
                            )
                        },
                        onToggleWishlist: {
                            Task { await viewModel.toggleWishlist(book) }
                        }
                    )
                }
            }
            .padding(.horizontal, Layout.horizontalPadding)
            .padding(.bottom, Layout.horizontalPadding)
        }
    }
}

private extension WishlistView {
    enum Layout {
        static let horizontalPadding: CGFloat = 32
        static let topPadding: CGFloat = 24
        /// 타이틀과 목록 사이
        static let titleSpacing: CGFloat = 32
        static let displayTracking: CGFloat = -0.56
        /// 카드 너비(100) + 간격(28) = 디자인의 128 간격
        static let columnSpacing: CGFloat = 28
        static let rowSpacing: CGFloat = 28
        static let columns = [
            GridItem(.adaptive(minimum: 100, maximum: 100), spacing: columnSpacing, alignment: .top)
        ]
        static let bottomButtonPadding: CGFloat = 12
    }
}

#Preview("데이터 있음") {
    @Previewable @State var viewModel = MyPageViewModel(userId: "user-1", services: .mock)
    NavigationStack {
        WishlistView(viewModel: viewModel)
    }
    .environment(SessionStore(services: .mock))
    .task { await viewModel.load() }
}

#Preview("비어 있음") {
    @Previewable @State var viewModel = MyPageViewModel(userId: "user-2", services: .mock)
    NavigationStack {
        WishlistView(viewModel: viewModel)
    }
    .environment(SessionStore(services: .mock))
    .task { await viewModel.load() }
}
