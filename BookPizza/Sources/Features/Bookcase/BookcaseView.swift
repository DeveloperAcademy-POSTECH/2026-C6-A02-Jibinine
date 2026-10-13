//
//  BookcaseView.swift
//  BookPizza
//
//  Created by kosoobin on 10/6/26.
//

import SwiftUI

/// 책장 탭
struct BookcaseView: View {
    @State private var viewModel: BookcaseViewModel
    /// 책장 화면의 단일 카드 선택 상태
    @State private var selectedBookID: Book.ID?

    /// 인증 연결 전 화면 개발용 Mock ViewModel 구성
    init() {
        let services = AppServices.mock
        _viewModel = State(
            initialValue: BookcaseViewModel(
                userID: AppUser.mock.id,
                bookService: services.book,
                userService: services.user
            )
        )
        _selectedBookID = State(initialValue: nil)
    }

    /// 인증 연결 이후 실제 사용자 ViewModel 주입 경계
    init(viewModel: BookcaseViewModel) {
        _viewModel = State(initialValue: viewModel)
        _selectedBookID = State(initialValue: nil)
    }

    var body: some View {
        ScrollView{
            VStack(alignment: .leading, spacing : 32) {
                Text("책장")
                    .font(Font.Pretendard.display)

                BookSearchControlsView(
                    searchText: searchTextBinding,
                    searchField: searchFieldBinding
                )

                bookcaseContent
            }
            .padding(.horizontal, 32)
            .padding(.top, 32)

        }
        .task {
            await viewModel.loadIfNeeded()
        }
        .background(Color.surfaceCanvas)
    }
}

private extension BookcaseView {
    /// ViewModel 상태 기반 책장 콘텐츠 분기
    @ViewBuilder
    var bookcaseContent: some View {
        switch viewModel.loadState {
        case .idle, .loading:
            BookcaseStateView(state: .loading)

        case .failed:
            BookcaseStateView(state: .loadFailed) {
                Task {
                    await viewModel.retryLoading()
                }
            }

        case .loaded:
            loadedContent
        }
    }

    /// 초기 조회 완료 이후 검색 상태 분기
    @ViewBuilder
    var loadedContent: some View {
        switch viewModel.searchState {
        case .searching:
            BookcaseStateView(state: .searching)

        case .failed:
            BookcaseStateView(state: .searchFailed) {
                viewModel.retrySearch()
            }

        case .idle:
            if viewModel.isSearchResultEmpty {
                BookcaseStateView(
                    state: .searchEmpty(query: viewModel.searchText)
                )
            } else {
                bookGrid
            }
        }
    }

    /// 조회와 검색 결과를 표시하는 적응형 카드 목록
    var bookGrid: some View {
        LazyVGrid(
            columns: Layout.columns,
            alignment: .leading,
            spacing: Layout.verticalSpacing
        ) {
            ForEach(viewModel.books) { book in
                BookCardView(
                    book: book,
                    coverAssetName: Book.mockCoverAssetNames[book.id],
                    isSelected: selectedBookID == book.id,
                    isWishlisted: viewModel.isWishlisted(book),
                    isWishlistUpdating: viewModel.isUpdatingWishlist(book),
                    onSelect: {
                        selectedBookID = selectedBookID == book.id
                            ? nil
                            : book.id
                    },
                    onToggleWishlist: {
                        Task {
                            await viewModel.toggleWishlist(for: book)
                        }
                    }
                )
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// 검색 입력과 ViewModel 디바운스 연결
    var searchTextBinding: Binding<String> {
        Binding(
            get: { viewModel.searchText },
            set: { viewModel.updateSearchText($0) }
        )
    }

    /// 검색 기준과 즉시 재조회 연결
    var searchFieldBinding: Binding<BookSearchField> {
        Binding(
            get: { viewModel.searchField },
            set: { viewModel.selectSearchField($0) }
        )
    }

    enum Layout {
        static let columns = [
            GridItem(
                .adaptive(minimum: BookCardView.preferredWidth),
                spacing: horizontalSpacing,
                alignment: .top
            )
        ]

        static let horizontalSpacing: CGFloat = 13.5
        static let verticalSpacing: CGFloat = 28
    }
}

#Preview {
    NavigationStack {
        BookcaseView()
    }
}
