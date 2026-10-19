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

    private let userID: AppUser.ID
    private let services: AppServices

    /// 인증 연결 전 화면 개발용 Mock ViewModel 구성
    init() {
        let services = AppServices.mock
        let userID = AppUser.mock.id

        self.services = services
        self.userID = userID
        _viewModel = State(
            initialValue: BookcaseViewModel(
                userID: userID,
                bookService: services.book,
                userService: services.user
            )
        )
        _selectedBookID = State(initialValue: nil)
    }

    /// 인증된 사용자와 앱 서비스를 전달받아 실제 책장 ViewModel을 구성
    init(
        userID: AppUser.ID,
        services: AppServices
    ) {
        self.init(
            viewModel: BookcaseViewModel(
                userID: userID,
                bookService: services.book,
                userService: services.user
            ),
            userID: userID,
            services: services
        )
    }

    /// 인증 연결 이후 실제 사용자 ViewModel 주입 경계
    init(
        viewModel: BookcaseViewModel,
        userID: AppUser.ID,
        services: AppServices
    ) {
        self.userID = userID
        self.services = services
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
        .overlay(alignment: .bottom) {
            feedbackOverlay
        }
        .animation(
            .easeInOut(duration: Layout.feedbackAnimationDuration),
            value: viewModel.feedback?.id
        )
        .task(id: viewModel.feedback?.id) {
            await dismissFeedbackAfterDelay()
        }
        .fullScreenCover(isPresented: isBookDetailPresented) {
            bookDetailPresentation
                .overlay(alignment: .bottom) {
                    feedbackOverlay
                }
                .animation(
                    .easeInOut(duration: Layout.feedbackAnimationDuration),
                    value: viewModel.feedback?.id
                )
                .presentationBackground(.clear)
        }
    }
}

private extension BookcaseView {
    /// ViewModel 작업 결과 기반 하단 Toast 표시
    @ViewBuilder
    var feedbackOverlay: some View {
        if let feedback = viewModel.feedback {
            FeedbackToastView(message: feedbackMessage(for: feedback.kind))
                .padding(.bottom, Layout.feedbackBottomPadding)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    /// 피드백 종류별 사용자 안내 문구
    func feedbackMessage(for kind: BookcaseViewModel.Feedback.Kind) -> String {
        switch kind {
        case .wishlistAdded:
            "위시리스트에 추가되었어요."
        case .wishlistUpdateFailed:
            "위시리스트를 변경하지 못했어요."
        }
    }

    /// 새로운 피드백 기준 자동 해제
    func dismissFeedbackAfterDelay() async {
        guard let feedback = viewModel.feedback else { return }

        do {
            try await Task.sleep(for: .seconds(Layout.feedbackDisplayDuration))
        } catch {
            return
        }

        viewModel.dismissFeedback(id: feedback.id)
    }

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
                        withAnimation(.easeInOut) {
                            selectedBookID = book.id
                        }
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

    /// 상세 프레젠테이션 표시 상태와 책 선택 상태의 단일 바인딩
    var isBookDetailPresented: Binding<Bool> {
        Binding(
            get: { selectedBookID != nil },
            set: { isPresented in
                if !isPresented {
                    selectedBookID = nil
                }
            }
        )
    }

    /// 현재 상세 프레젠테이션 대상 책 해석
    var selectedBook: Book? {
        guard let selectedBookID else { return nil }
        return viewModel.books.first { $0.id == selectedBookID }
    }

    /// 선택 책과 인접 책의 수평 상세 시트 조합
    @ViewBuilder
    var bookDetailPresentation: some View {
        if let book = selectedBook {
            BookDetailPresentationView(
                books: viewModel.books,
                initialBookID: book.id,
                userID: userID,
                services: services,
                isWishlisted: { pageBook in
                    viewModel.isWishlisted(pageBook)
                },
                isWishlistUpdating: { pageBook in
                    viewModel.isUpdatingWishlist(pageBook)
                },
                onToggleWishlist: { pageBook in
                    Task {
                        await viewModel.toggleWishlist(for: pageBook)
                    }
                },
                onStartExchangeReading: { _ in },
                onShowAllReviews: { _ in },
                onVisibleBookChange: { bookID in
                    selectedBookID = bookID
                },
                onDismiss: clearSelection
            )
        }
    }

    /// 상세 프레젠테이션 종료 후 카드 선택 상태 해제
    func clearSelection() {
        withAnimation(.easeInOut) {
            selectedBookID = nil
        }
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
        static let feedbackBottomPadding: CGFloat = 12
        static let feedbackDisplayDuration: Double = 2
        static let feedbackAnimationDuration: Double = 0.2
    }
}

#Preview {
    NavigationStack {
        BookcaseView()
    }
}
