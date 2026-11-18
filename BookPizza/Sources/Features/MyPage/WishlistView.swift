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
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.selectTab) private var selectTab
    @Environment(\.isDuoDevice) private var isDuoDevice
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let viewModel: MyPageViewModel
    @State private var detailSelection: WishlistBookDetailSelection?

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.titleSpacing) {
            Text("책 위시리스트")
                .font(Font.Pretendard.display)
                .tracking(Layout.displayTracking)
                .foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
                // 목록을 넘기기 전에 몇 권인지 먼저 듣게 한다 (하트를 빼면 바로 줄어든 개수로 읽힘)
                .accessibilityLabel(voiceOver("profile.wishlist.count", "책 위시리스트 \(viewModel.wishlistBooks.count)권"))
                .padding(.horizontal, windowLayout.horizontalPadding)

            if viewModel.wishlistBooks.isEmpty {
                MyPageEmptyMessageView(
                    message: String(localized: "위시리스트가 비어 있어요."),
                    imageName: "pizza-heart-broken",
                    spokenMessage: voiceOver("profile.wishlist.empty", "위시리스트가 비어 있어요.")
                )
            } else {
                bookGrid
            }
        }
        .padding(.top, windowLayout.contentTopPadding(iPad: 24))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.surfaceCanvas)
        // 뒤로가기를 본문 좌우 여백에 맞춘 상단 줄
        .navigationHeader()
        .safeAreaInset(edge: .bottom) {
            if viewModel.wishlistBooks.isEmpty {
                Button("책 살펴보기") {
                    selectTab(.bookcase)
                }
                .buttonStyle(.primary)
                .accessibilityLabel(voiceOver("profile.browseBooks", "책 살펴보기"))
                .accessibilityHint(voiceOver("profile.browseBooks.hint", "책장 탭으로 이동해요"))
                .padding(.horizontal, windowLayout.horizontalPadding)
                .padding(.bottom, Layout.bottomButtonPadding)
            }
        }
        .myPageFeedbackToast(viewModel)
        .wishlistBookDetail(selection: $detailSelection, viewModel: viewModel)
    }

    /// 책 카드 그리드 (마이페이지와 같은 .wishlist 카드, 책장과 같은 열 규칙으로 화면 너비에 맞춰 열 개수 자동)
    private var bookGrid: some View {
        let usesCompactLayout = windowLayout.usesCompactLayout
        // 좁은 화면은 책장과 같은 열 수·카드 너비를 사용한다
        let metrics = BookGridMetrics(
            availableWidth: max(0, windowLayout.width - windowLayout.horizontalPadding * 2),
            usesCompactLayout: usesCompactLayout,
            isDuoDevice: isDuoDevice,
            horizontalSizeClass: horizontalSizeClass,
            dynamicTypeSize: dynamicTypeSize
        )
        let columns = usesCompactLayout
            ? Array(repeating: GridItem(.flexible(minimum: 0), spacing: metrics.spacing, alignment: .top), count: metrics.count)
            : Layout.columns

        return ScrollView {
            LazyVGrid(columns: columns, alignment: .leading, spacing: Layout.rowSpacing) {
                ForEach(viewModel.wishlistBooks) { book in
                    BookCardView(
                        book: book,
                        compactWidth: usesCompactLayout ? metrics.cardWidth : nil,
                        isWishlisted: true,
                        isWishlistUpdating: viewModel.isUpdatingWishlist(book),
                        presentation: .wishlist,
                        onSelect: {
                            // 커버는 애니메이션 없이 열고, 시트만 BookDetailCoverContainer가 올린다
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
            .padding(.horizontal, windowLayout.horizontalPadding)
            .padding(.bottom, 32)
        }
    }
}

private extension WishlistView {
    enum Layout {
        /// 타이틀과 목록 사이
        static let titleSpacing: CGFloat = 32
        static let displayTracking: CGFloat = -0.56
        /// 책장(BookcaseView)과 같은 열 간격 · 줄 간격
        static let columnSpacing: CGFloat = 13.5
        static let rowSpacing: CGFloat = 28
        static let columns = [
            GridItem(.adaptive(minimum: BookCardView.preferredWidth), spacing: columnSpacing, alignment: .top)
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
    .environment(BookDetailOverlayCoordinator())
    .task { await viewModel.load() }
}

#Preview("비어 있음") {
    @Previewable @State var viewModel = MyPageViewModel(userId: "user-2", services: .mock)
    NavigationStack {
        WishlistView(viewModel: viewModel)
    }
    .environment(SessionStore(services: .mock))
    .environment(BookDetailOverlayCoordinator())
    .task { await viewModel.load() }
}
