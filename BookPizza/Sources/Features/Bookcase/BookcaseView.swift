//
//  BookcaseView.swift
//  BookPizza
//
//  Created by kosoobin on 10/6/26.
//

import SwiftUI

/// 책장 탭
struct BookcaseView: View {
    @Environment(\.isDuoDevice) private var isDuoDevice
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.openRoom) private var openRoom
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(BookDetailOverlayCoordinator.self) private var detailOverlay

    @State private var viewModel: BookcaseViewModel

    /// 책장 화면의 단일 카드 선택 상태
    @State private var selectedBookID: Book.ID?

    /// 상세 시트 종료 후 표시할 리뷰 전체보기 정보
    @State private var reviewListPresentation: ReviewListPresentation?

    /// 상세 시트가 닫히는 동안 보관하는 리뷰 전체보기 정보
    @State private var pendingReviewListPresentation: ReviewListPresentation?

    /// 책 선택 상태로 시작할 방 생성 흐름의 대상 책
    @State private var roomCreationBook: Book?

    /// 상세 시트가 닫히는 동안 보관하는 방 생성 대상 책
    @State private var pendingRoomCreationBook: Book?

    /// 상세 시트가 닫힌 뒤 미리보기로 전달할 책
    @State private var pendingPreviewBook: Book?

    @State private var previewBook: Book?

    /// 방 생성 전체 화면이 닫힌 뒤 교환독서 탭에서 열 방
    @State private var createdRoomIDToOpen: Room.ID?

    /// Guest가 로그인이 필요한 기능을 선택했을 때 표시하는 공통 안내
    @State private var showsAuthenticationAlert = false

    private let userID: AppUser.ID?
    private let services: AppServices
    private let coverAssetNames: [Book.ID: String]
    private let isActive: Bool

    /// 인증된 사용자와 앱 서비스를 전달받아 실제 책장 ViewModel을 구성
    init(
        userID: AppUser.ID,
        services: AppServices,
        coverAssetNames: [Book.ID: String] = [:],
        isActive: Bool = true
    ) {
        self.init(
            viewModel: BookcaseViewModel(
                userID: userID,
                bookService: services.book,
                userService: services.user
            ),
            userID: userID,
            services: services,
            coverAssetNames: coverAssetNames,
            isActive: isActive
        )
    }

    /// Guest 책장: 공개 책 목록·검색·상세만 사용하고 사용자 데이터는 조회하지 않습니다.
    init(
        services: AppServices,
        coverAssetNames: [Book.ID: String] = [:],
        isActive: Bool = true
    ) {
        self.init(
            viewModel: BookcaseViewModel(
                bookService: services.book
            ),
            userID: nil,
            services: services,
            coverAssetNames: coverAssetNames,
            isActive: isActive
        )
    }

    /// 인증 연결 이후 실제 사용자 ViewModel 주입 경계
    init(
        viewModel: BookcaseViewModel,
        userID: AppUser.ID?,
        services: AppServices,
        coverAssetNames: [Book.ID: String] = [:],
        isActive: Bool = true
    ) {
        self.userID = userID
        self.services = services
        self.coverAssetNames = coverAssetNames
        self.isActive = isActive

        _viewModel = State(initialValue: viewModel)
        _selectedBookID = State(initialValue: nil)
    }

    var body: some View {
        GeometryReader { geometry in
            let layout = AppWindowLayout(width: geometry.size.width)
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    VStack(alignment: .leading, spacing: 32) {
                        // 로그인하면 + 버튼이 있어서, VoiceOver 제목은 roomAddFloatingButton이 같은 자리에 대신 둔다 (게스트는 원래 제목)
                        TabScreenTitle("책장", anchorsAccessibilityTitle: userID != nil, accessibilityTitle: voiceOver("tab.bookcase", "책장"))

                        VStack(alignment: .leading, spacing: 16) {
                            BookSearchControlsView(
                                searchText: searchTextBinding,
                                languageFilter: $viewModel.languageFilter
                            )

                            if isShowingEmptySearchResults {
                                Text("검색결과 0개")
                                    .font(Font.Pretendard.caption)
                                    .foregroundStyle(Color.textSecondary)
                                    .accessibilityLabel(voiceOver("creation.books.searchCount", "검색결과 \(0)개"))
                            }
                        }
                    }

                    bookcaseContent(availableWidth: max(0, geometry.size.width - layout.horizontalPadding * 2), usesCompactLayout: layout.usesCompactLayout)
                        .frame(maxHeight: isShowingEmptyResults ? .infinity : nil)
                }
                .tabScreenPadding()
                // 검색·필터 결과가 없으면 검색 영역 아래 남은 높이를 채워 안내를 중앙에 놓는다.
                .frame(
                    minHeight: isShowingEmptyResults
                        ? geometry.size.height
                        : nil,
                    alignment: .topLeading
                )
                .frame(
                    width: geometry.size.width,
                    alignment: .topLeading
                )
            }
            .environment(\.appWindowLayout, layout)
        }
        .phoneTabHeader("책장", anchorsAccessibilityTitle: userID != nil, accessibilityTitle: voiceOver("books.library.phoneTitle", "RETO, 책장"))
        .toolbar(.hidden, for: .navigationBar)
        .task(id: isActive) {
            guard isActive else { return }

            let phase = viewModel.loadState == .loaded
                ? "refresh"
                : "initial"

            await PerformanceSignpost.$loadingContext.withValue(
                "bookcase request=\(UUID().uuidString) phase=\(phase)"
            ) {
                await PerformanceSignpost.measureLoading(
                    "BookcaseRefresh"
                ) {
                    await viewModel.refreshWishlist()
                }

                PerformanceSignpost.loadingEvent(
                    "BookcaseLoadState",
                    detail: "state=\(viewModel.loadState)"
                )
            }
        }
        // 방 만들기·참여 플로팅 버튼 (로그인한 경우에만). 방에 들어가면 교환독서 탭에서 연다
        .roomAddFloatingButton(
            tabTitle: RoomAddButtonTabTitle(
                phone: voiceOver("books.library.phoneTitle", "RETO, 책장"),
                tablet: voiceOver("tab.bookcase", "책장")
            )
        )
        .onAppear {
            PerformanceSignpost.loadingEvent(
                "BookcaseRootAppeared",
                detail: "active=\(isActive) state=\(viewModel.loadState)"
            )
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
        .authenticationRequiredAlert(
            isPresented: $showsAuthenticationAlert
        )
        .fullScreenCover(
            item: $reviewListPresentation
        ) { presentation in
            NavigationStack {
                BookReviewListView(
                    reviewItems: presentation.reviewItems
                )
            }
        }
        .fullScreenCover(
            item: $previewBook,
            onDismiss: presentPendingDetailDestinationIfNeeded
        ) { book in
            BookPreviewView(
                book: book,
                documentService: services.bookDocument,
                onStartExchangeReading: userID == nil ? nil : {
                    pendingRoomCreationBook = book
                    previewBook = nil
                }
            )
        }
        .fullScreenCover(
            item: $roomCreationBook,
            onDismiss: openCreatedRoomIfNeeded
        ) { book in
            if let userID {
                RoomCreationFlowView(
                    userID: userID,
                    services: services,
                    initialBook: book,
                    bookSelectionPolicy: .locked,
                    onDismiss: dismissRoomCreation,
                    onEnterRoom: { room in
                        createdRoomIDToOpen = room.id
                        dismissRoomCreation()
                    }
                )
            }
        }
    }
}

private extension BookcaseView {

    // MARK: - Detail Presentation

    /// 선택한 책의 상세 화면을 최상위 오버레이에 표시
    func presentBookDetail(_ book: Book) {
        guard selectedBookID == nil else { return }
        guard detailOverlay.content == nil else { return }

        selectedBookID = book.id

        detailOverlay.present {
            BookDetailPresentationView(
                books: viewModel.books,
                initialBookID: book.id,
                userID: userID,
                services: services,
                coverAssetNames: coverAssetNames,
                isWishlisted: { pageBook in
                    viewModel.isWishlisted(pageBook)
                },
                isWishlistUpdating: { pageBook in
                    viewModel.isUpdatingWishlist(pageBook)
                },
                onToggleWishlist: { pageBook in
                    toggleWishlist(for: pageBook)
                },
                onStartExchangeReading: { pageBook in
                    if userID == nil {
                        showsAuthenticationAlert = true
                    } else {
                        prepareRoomCreation(for: pageBook)
                    }
                },
                onPreviewBook: { pageBook in
                    prepareBookPreview(for: pageBook)
                },
                onShowAllReviews: { pageBook, reviewItems in
                    if userID == nil {
                        showsAuthenticationAlert = true
                    } else {
                        prepareReviewListPresentation(
                            for: pageBook,
                            reviewItems: reviewItems
                        )
                    }
                },
                onVisibleBookChange: { bookID in
                    selectedBookID = bookID
                },
                onDismiss: {
                    clearSelection()
                }
            )
            .overlay(alignment: .bottom) {
                feedbackOverlay
            }
            .animation(
                .easeInOut(
                    duration: Layout.feedbackAnimationDuration
                ),
                value: viewModel.feedback?.id
            )
        } onDismissCompleted: {
            selectedBookID = nil
            presentPendingDetailDestinationIfNeeded()
        }
    }

    /// 상세 프레젠테이션 종료 후 카드 선택 상태 해제
    func clearSelection() {
        detailOverlay.dismiss()
    }

    // MARK: - Feedback

    /// ViewModel 작업 결과 기반 하단 Toast 표시
    @ViewBuilder
    var feedbackOverlay: some View {
        if let feedback = viewModel.feedback {
            FeedbackToastView(
                message: feedbackMessage(for: feedback.kind)
            )
            .accessibilityLabel(feedbackAccessibilityLabel(for: feedback.kind))
            .padding(
                .bottom,
                Layout.feedbackBottomPadding
            )
            .transition(
                .move(edge: .bottom)
                    .combined(with: .opacity)
            )
        }
    }

    /// 피드백 종류별 사용자 안내 문구
    func feedbackMessage(
        for kind: BookcaseViewModel.Feedback.Kind
    ) -> String {
        switch kind {
        case .wishlistAdded:
            "위시리스트에 추가되었어요."

        case .wishlistRemoved:
            "위시리스트에서 삭제되었어요."

        case .wishlistUpdateFailed:
            "위시리스트를 변경하지 못했어요."
        }
    }

    func feedbackAccessibilityLabel(for kind: BookcaseViewModel.Feedback.Kind) -> String {
        switch kind {
        case .wishlistAdded: voiceOver("books.wishlist.addedFeedback", "위시리스트에 추가되었어요.")
        case .wishlistRemoved: voiceOver("books.wishlist.removedFeedback", "위시리스트에서 삭제되었어요.")
        case .wishlistUpdateFailed: voiceOver("books.wishlist.failed", "위시리스트를 변경하지 못했어요.")
        }
    }

    /// 새로운 피드백 기준 자동 해제
    func dismissFeedbackAfterDelay() async {
        guard let feedback = viewModel.feedback else { return }

        do {
            try await Task.sleep(
                for: .seconds(Layout.feedbackDisplayDuration)
            )
        } catch {
            return
        }

        viewModel.dismissFeedback(id: feedback.id)
    }

    // MARK: - Bookcase Content

    /// 검색 중이나 실패 상태에는 빈 결과 레이아웃을 적용하지 않는다.
    var isShowingEmptySearchResults: Bool {
        viewModel.isSearchResultEmpty
            && viewModel.searchState == .idle
    }

    /// 검색 결과 또는 언어 필터 결과가 비어 안내를 가운데에 놓는 상태
    var isShowingEmptyResults: Bool {
        isShowingEmptySearchResults
            || (viewModel.isFilterResultEmpty && viewModel.searchState == .idle)
    }

    /// ViewModel 상태 기반 책장 콘텐츠 분기
    @ViewBuilder
    func bookcaseContent(availableWidth: CGFloat, usesCompactLayout: Bool) -> some View {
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
            loadedContent(availableWidth: availableWidth, usesCompactLayout: usesCompactLayout)
        }
    }

    /// 초기 조회 완료 이후 검색 상태 분기
    @ViewBuilder
    func loadedContent(availableWidth: CGFloat, usesCompactLayout: Bool) -> some View {
        switch viewModel.searchState {
        case .searching:
            BookcaseStateView(state: .searching)

        case .failed:
            BookcaseStateView(state: .searchFailed) {
                viewModel.retrySearch()
            }

        case .idle:
            if viewModel.isSearchResultEmpty {
                BookcaseStateView(state: .searchEmpty)
            } else if viewModel.isFilterResultEmpty {
                BookcaseStateView(state: .filterEmpty(viewModel.languageFilter))
            } else {
                bookGrid(availableWidth: availableWidth, usesCompactLayout: usesCompactLayout)
            }
        }
    }

    /// 조회와 검색 결과를 표시하는 적응형 카드 목록
    func bookGrid(availableWidth: CGFloat, usesCompactLayout: Bool) -> some View {
        let metrics = BookGridMetrics(
            availableWidth: availableWidth,
            usesCompactLayout: usesCompactLayout,
            isDuoDevice: isDuoDevice,
            horizontalSizeClass: horizontalSizeClass,
            dynamicTypeSize: dynamicTypeSize
        )
        let cardWidth = metrics.cardWidth
        let columns = usesCompactLayout
            ? Array(repeating: GridItem(.flexible(minimum: 0), spacing: metrics.spacing), count: metrics.count)
            : Layout.columns
        return LazyVGrid(
            columns: columns,
            alignment: .leading,
            spacing: Layout.verticalSpacing
        ) {
            ForEach(viewModel.books) { book in
                BookCardView(
                    book: book,
                    coverAssetName: coverAssetNames[book.id],
                    isSelected: selectedBookID == book.id,
                    compactWidth: usesCompactLayout ? cardWidth : nil,
                    isWishlisted: viewModel.isWishlisted(book),
                    isWishlistUpdating: viewModel.isUpdatingWishlist(book),
                    requiresWishlistLogin: userID == nil,
                    onSelect: {
                        presentBookDetail(book)
                    },
                    onToggleWishlist: {
                        toggleWishlist(for: book)
                    }
                )
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Search

    /// 검색 입력과 ViewModel 디바운스 연결
    var searchTextBinding: Binding<String> {
        Binding(
            get: {
                viewModel.searchText
            },
            set: {
                viewModel.updateSearchText($0)
            }
        )
    }

    // MARK: - Wishlist

    /// 인증 상태에 따라 위시리스트 변경 또는 로그인 안내를 수행합니다.
    func toggleWishlist(for book: Book) {
        guard userID != nil else {
            showsAuthenticationAlert = true
            return
        }

        Task {
            await viewModel.toggleWishlist(for: book)
        }
    }

    // MARK: - Detail Navigation

    /// 현재 상세 데이터를 보관한 뒤 상세 시트 닫기 시작
    func prepareReviewListPresentation(
        for book: Book,
        reviewItems: [BookDetailViewModel.ReviewItem]
    ) {
        pendingReviewListPresentation = ReviewListPresentation(
            bookID: book.id,
            reviewItems: reviewItems
        )

        clearSelection()
    }

    /// 상세 시트 종료가 완료된 뒤 대기 중인 다음 화면 표시
    func presentPendingDetailDestinationIfNeeded() {
        if let pendingPreviewBook {
            self.pendingPreviewBook = nil
            previewBook = pendingPreviewBook
            return
        }

        if let pendingReviewListPresentation {
            self.pendingReviewListPresentation = nil
            reviewListPresentation = pendingReviewListPresentation
            return
        }

        guard let pendingRoomCreationBook else { return }

        self.pendingRoomCreationBook = nil
        roomCreationBook = pendingRoomCreationBook
    }

    /// 선택한 책을 보관한 뒤 상세 시트 닫기 시작
    func prepareRoomCreation(for book: Book) {
        pendingRoomCreationBook = book
        clearSelection()
    }

    /// 선택한 책을 보관하고 상세 시트를 닫은 뒤 미리보기를 연다.
    func prepareBookPreview(for book: Book) {
        pendingPreviewBook = book
        clearSelection()
    }

    /// 방 생성 흐름을 닫고 책장으로 복귀
    func dismissRoomCreation() {
        roomCreationBook = nil
    }

    /// 방 생성 화면과 방 상세 전환이 겹치지 않도록 모달 종료 후 이동
    func openCreatedRoomIfNeeded() {
        guard let createdRoomIDToOpen else { return }

        self.createdRoomIDToOpen = nil
        openRoom(createdRoomIDToOpen)
    }

    // MARK: - Models

    struct ReviewListPresentation: Identifiable {
        let bookID: Book.ID
        let reviewItems: [BookDetailViewModel.ReviewItem]

        var id: Book.ID {
            bookID
        }
    }

    // MARK: - Layout

    enum Layout {
        static let columns = [
            GridItem(
                .adaptive(
                    minimum: BookCardView.preferredWidth
                ),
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
        BookcaseView(
            userID: AppUser.mock.id,
            services: .mock,
            coverAssetNames: Book.mockCoverAssetNames
        )
    }
    .environment(BookDetailOverlayCoordinator())
}
