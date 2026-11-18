//
//  RoomCreationBookPickerView.swift
//  BookPizza
//

import SwiftUI

/// 위시리스트 선택과 책 검색 상태 조합
struct RoomCreationBookPickerView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Bindable var viewModel: RoomCreationViewModel
    private let coverAssetNames: [Book.ID: String]
    private let rotorNamespace: Namespace.ID?
    
    /// 실제 앱은 원격 표지, Preview는 주입받은 목업 Asset 사용
    init(
        viewModel: RoomCreationViewModel,
        coverAssetNames: [Book.ID: String] = [:],
        rotorNamespace: Namespace.ID? = nil
    ) {
        _viewModel = Bindable(viewModel)
        self.coverAssetNames = coverAssetNames
        self.rotorNamespace = rotorNamespace
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: Layout.labelSpacing) {
            HStack {
                sectionTitle
                
                Spacer()
                // 검색 중에는 검색창 옆 닫기 버튼으로 나가므로 머리 버튼을 숨긴다
                if viewModel.bookSelectionPolicy == .editable && viewModel.selectionMode != .search {
                    searchModeButton
                }
            }
            // 검색 버튼이 사라져도 아래 요소가 올라오지 않도록 버튼 높이만큼 고정
            .frame(minHeight: Layout.searchModeButtonSize)
            
            if viewModel.bookSelectionPolicy == .locked {
                RoomCreationSelectedBookRow(viewModel: viewModel)
            } else {
                switch viewModel.selectionMode {
                case .wishlist:
                    wishlistSelectionContent
                case .search:
                    searchSelectionContent
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var sectionTitle: some View {
        let title = Text("책 고르기")
            .font(Font.Pretendard.title2)
            .tracking(-0.36)
            .foregroundStyle(Color.textPrimary)
            .accessibilityAddTraits(.isHeader)
            .accessibilityLabel(voiceOver("creation.books.heading", "책 고르기"))

        if let rotorNamespace {
            title
                .accessibilityHint(voiceOver("creation.books.rotorHint", "방 만들기 단계 로터로 다음 버튼에 이동할 수 있어요."))
                .accessibilityRotorEntry(id: RoomCreationRotorStop.bookPicker, in: rotorNamespace)
        } else {
            title
        }
    }
    
    /// 검색 진입 버튼 (닫기는 검색창 옆 닫기 버튼)
    private var searchModeButton: some View {
        Button {
            viewModel.setSearchPresented(true)
        } label: {
            Image("search")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
                .foregroundStyle(.accent)
        }
        .buttonStyle(.plain)
        .frame(width: Layout.searchModeButtonSize, height: Layout.searchModeButtonSize)
        .contentShape(Circle())
        .platformGlassEffect(interactive: true, in: Circle())
        .accessibilityLabel(voiceOver("creation.books.search", "책 검색"))
    }
    
    private var wishlistSelectionContent: some View {
        VStack(alignment: .leading, spacing: Layout.labelSpacing) {
            if shouldShowWishlistPanel {
                wishlistPanel
            }
            allBooksPanel
        }
    }
    
    /// 정상 조회된 위시리스트가 비어 있으면 섹션과 해당 여백을 함께 제거
    private var shouldShowWishlistPanel: Bool {
        viewModel.wishlistLoadState != .loaded || !viewModel.wishlistBooks.isEmpty
    }
    
    @ViewBuilder
    private var wishlistPanel: some View {
        VStack(alignment: .leading, spacing: Layout.panelSpacing) {
            RoomCreationPanelTitle(title: "내 위시리스트", iconName: "heart-fill")
                .accessibilityLabel(voiceOver("creation.books.wishlist", "내 위시리스트"))
            
            switch viewModel.wishlistLoadState {
            case .idle, .loading:
                VStack(spacing: 8) {
                    DoughLoadingIndicator()
                    Text("위시리스트 불러오는 중")
                }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(voiceOver("creation.books.wishlistLoading", "위시리스트 불러오는 중"))
                    .frame(maxWidth: .infinity, minHeight: Layout.bookListHeight)
            case .failed:
                ContentUnavailableView {
                    Label(
                        "위시리스트를 불러오지 못했어요.",
                        systemImage: "exclamationmark.arrow.triangle.2.circlepath"
                    )
                    .accessibilityLabel(voiceOver("creation.books.wishlistFailed", "위시리스트를 불러오지 못했어요."))
                } actions: {
                    Button("다시 시도") {
                        Task { await viewModel.retryLoading() }
                    }
                    .accessibilityLabel(voiceOver("room.list.loading.retry", "다시 시도"))
                }
                .frame(maxWidth: .infinity, minHeight: Layout.bookListHeight)
            case .loaded:
                bookScroller(books: viewModel.wishlistBooks)
            }
        }
        .padding(Layout.panelPadding)
        .background(Color.surfaceEmphasized, in: .rect(cornerRadius: Layout.cornerRadius))
        .shadow(color: Color.shadowCard, radius: Layout.shadowRadius)
    }
    
    @ViewBuilder
    private var allBooksPanel: some View {
        VStack(alignment: .leading, spacing: Layout.panelSpacing) {
            RoomCreationPanelTitle(title: "전체 책 목록", iconName: "book")
                .accessibilityLabel(voiceOver("creation.books.all", "전체 책 목록"))
            
            switch viewModel.allBooksLoadState {
            case .idle, .loading:
                VStack(spacing: 8) {
                    DoughLoadingIndicator()
                    Text("전체 책 불러오는 중")
                }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(voiceOver("creation.books.loading", "전체 책 불러오는 중"))
                    .frame(maxWidth: .infinity, minHeight: Layout.bookListHeight)
            case .failed:
                ContentUnavailableView {
                    Label(
                        "전체 책을 불러오지 못했어요.",
                        systemImage: "exclamationmark.arrow.triangle.2.circlepath"
                    )
                    .accessibilityLabel(voiceOver("creation.books.failed", "전체 책을 불러오지 못했어요."))
                } actions: {
                    Button("다시 시도") {
                        Task { await viewModel.retryLoading() }
                    }
                    .accessibilityLabel(voiceOver("room.list.loading.retry", "다시 시도"))
                }
                .frame(maxWidth: .infinity, minHeight: Layout.bookListHeight)
            case .loaded:
                if viewModel.allBooks.isEmpty {
                    ContentUnavailableView("등록된 책이 없어요.", systemImage: "books.vertical")
                        .accessibilityLabel(voiceOver("creation.books.empty", "등록된 책이 없어요."))
                        .frame(maxWidth: .infinity, minHeight: Layout.bookListHeight)
                } else {
                    bookGrid(books: viewModel.allBooks)
                }
            }
        }
        .padding(Layout.panelPadding)
        .background(Color.surfaceEmphasized, in: .rect(cornerRadius: Layout.cornerRadius))
        .shadow(color: Color.shadowCard, radius: Layout.shadowRadius)
    }
    
    private var searchSelectionContent: some View {
        VStack(alignment: .leading, spacing: Layout.searchContentSpacing) {
            BookSearchControlsView(
                searchText: searchTextBinding,
                languageFilter: $viewModel.languageFilter,
                onClose: { viewModel.setSearchPresented(false) },
                focusesOnAppear: true
            )
            
            Text("검색결과 \(viewModel.searchResultCount)개")
                .font(Font.Pretendard.caption)
                .foregroundStyle(Color.textSecondary)
            .accessibilityLabel(voiceOver("creation.books.searchCount", "검색결과 \(viewModel.searchResultCount)개"))
            
            searchResultsContent
        }
    }
    
    @ViewBuilder
    private var searchResultsContent: some View {
        switch viewModel.searchState {
        case .searching:
            searchPanel {
                VStack(spacing: 8) {
                    DoughLoadingIndicator()
                    Text("검색 중")
                }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(voiceOver("creation.books.searchLoading", "검색 중"))
            }
        case .failed:
            searchPanel {
                ContentUnavailableView {
                    Label("검색하지 못했어요.", systemImage: "exclamationmark.magnifyingglass")
                        .accessibilityLabel(voiceOver("creation.books.searchFailed", "검색하지 못했어요."))
                } actions: {
                    Button("다시 시도", action: viewModel.retrySearch)
                    .accessibilityLabel(voiceOver("room.list.loading.retry", "다시 시도"))
                }
            }
        case .idle:
            if viewModel.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                searchMessage("검색어를 입력해 주세요.", spokenMessage: voiceOver("creation.books.queryRequired", "검색어를 입력해 주세요."))
            } else if viewModel.searchResults.isEmpty {
                searchMessage("검색 결과가 없어요.", spokenMessage: voiceOver("creation.books.noResults", "검색 결과가 없어요."))
            } else {
                bookScroller(books: viewModel.searchResults)
                    .padding(Layout.panelPadding)
                    .background(Color.surfaceEmphasized, in: .rect(cornerRadius: Layout.cornerRadius))
            }
        }
    }
    
    private func searchPanel<Content: View>(
        @ViewBuilder content: () -> Content
    ) -> some View {
        content()
            .frame(maxWidth: .infinity, minHeight: Layout.searchResultsHeight)
            .background(Color.surfaceEmphasized, in: .rect(cornerRadius: Layout.cornerRadius))
    }
    
    private func searchMessage(_ message: LocalizedStringKey, spokenMessage: String) -> some View {
        searchPanel {
            Text(message)
                .font(Font.Pretendard.body)
                .foregroundStyle(Color.textSecondary)
                .accessibilityLabel(spokenMessage)
        }
    }
    
    private func bookScroller(books: [Book]) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(books) { book in
                    bookCard(book)
                }
            }
        }
        .scrollIndicators(.hidden)
        // 높이를 고정하면 글자가 커질 때 책 제목이 한 줄로 잘린다 → 최소 높이만 (카드 높이만큼 늘어남)
        .frame(minHeight: Layout.bookListHeight)
    }
    
    /// 전체 책 목록은 화면 스크롤을 따라 세로로 이어지는 그리드로 표시
    private func bookGrid(books: [Book]) -> some View {
        LazyVGrid(columns: Layout.bookGridColumns, alignment: .leading, spacing: Layout.bookGridSpacing) {
            ForEach(books) { book in
                bookCard(book)
            }
        }
    }

    private func bookCard(_ book: Book) -> some View {
        BookCardView(
            book: book,
            coverAssetName: coverAssetNames[book.id],
            isSelected: viewModel.selectedBook?.id == book.id,
            presentation: .roomSelection,
            onSelect: { viewModel.toggleSelection(book) }
        )
    }

    private var searchTextBinding: Binding<String> {
        Binding(
            get: { viewModel.searchText },
            set: { viewModel.updateSearchText($0) }
        )
    }
}

/// 방 만들기에서 고른 책을 보여주고 선택을 해제하는 영역
/// - 책 목록을 스크롤해도 보이도록 하단 다음 버튼 위에 고정해서 사용
struct RoomCreationSelectedBookRow: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let viewModel: RoomCreationViewModel

    /// 접근성 글자 크기(AX1~AX5): "선택한 책" 제목 아래에 책 이름을 둔다 (한 줄이면 책 이름이 잘림)
    private var isLarge: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: RoomCreationBookPickerView.Layout.inlineSpacing))

        layout {
            RoomCreationPanelTitle(title: "선택한 책", iconName: "book")
                .accessibilityLabel(voiceOver("creation.books.selected", "선택한 책"))
            
            if !isLarge {
                Spacer(minLength: RoomCreationBookPickerView.Layout.inlineSpacing)
            }
            
            if let book = viewModel.selectedBook {
                // 책 이름과 해제(X) 버튼은 같은 줄에 둔다 (접근성 글자 크기에서 제목 아래로 내려가도 함께 이동)
                HStack(spacing: RoomCreationBookPickerView.Layout.inlineSpacing) {
                    Text("\(book.title) (\(book.author))")
                        .font(Font.Pretendard.body)
                        .foregroundStyle(Color.textPrimary)
                        .lineLimit(isLarge ? nil : 1)

                    if viewModel.bookSelectionPolicy == .editable {
                        Button(action: viewModel.clearSelection) {
                            Image("x")
                                .renderingMode(.template)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 18, height: 18)
                                .foregroundStyle(.accent)
                        }
                        .buttonStyle(.plain)
                        .frame(width: 34, height: 34)
                        .contentShape(Circle())
                        .platformGlassEffect(interactive: true, in: Circle())
                        .accessibilityLabel(voiceOver("creation.books.clearSelection", "선택한 책 해제"))
                    }
                }
            } else {
                Text("아직 선택한 책이 없어요.")
                    .font(Font.Pretendard.body)
                    .foregroundStyle(Color.textSecondary)
                    .accessibilityLabel(voiceOver("creation.books.noSelection", "아직 선택한 책이 없어요."))
            }
        }
        .padding(.horizontal, RoomCreationBookPickerView.Layout.controlHorizontalPadding)
        .padding(.vertical, isLarge ? 12 : 0)
        .frame(maxWidth: .infinity, minHeight: RoomCreationBookPickerView.Layout.controlHeight, alignment: .leading)
        .background(Color.surfaceEmphasized, in: .rect(cornerRadius: RoomCreationBookPickerView.Layout.cornerRadius))
    }
}

/// 선택한 책·위시리스트·전체 책 목록 제목 (아이콘은 앱 에셋 사용)
private struct RoomCreationPanelTitle: View {
    let title: LocalizedStringKey
    let iconName: String

    var body: some View {
        Label {
            Text(title)
                .font(Font.Pretendard.headline)
        } icon: {
            Image(iconName)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(
                    width: RoomCreationBookPickerView.Layout.panelIconSize,
                    height: RoomCreationBookPickerView.Layout.panelIconSize
                )
        }
        .foregroundStyle(Color.textAccent)
    }
}

private extension RoomCreationBookPickerView {
    enum Layout {
        static let labelSpacing: CGFloat = 16
        static let inlineSpacing: CGFloat = 12
        static let controlHorizontalPadding: CGFloat = 20
        static let controlHeight: CGFloat = 52
        static let cornerRadius: CGFloat = 16
        static let panelPadding: CGFloat = 20
        static let panelSpacing: CGFloat = 16
        static let bookListHeight: CGFloat = 221
        static let searchContentSpacing: CGFloat = 12
        static let searchResultsHeight: CGFloat = 226
        static let shadowRadius: CGFloat = 20
        static let searchModeButtonSize: CGFloat = 48
        static let panelIconSize: CGFloat = 20
        /// 방 선택 카드 너비를 기준으로 화면 폭에 맞춰 열 수를 정한다
        static let bookGridSpacing: CGFloat = 8
        static let bookGridColumns = [
            GridItem(.adaptive(minimum: BookCardView.roomSelectionWidth), spacing: bookGridSpacing, alignment: .top)
        ]
    }
}

#Preview("Wishlist") {
    @Previewable @State var viewModel = RoomCreationViewModel(
        userID: AppUser.mock.id,
        services: .mock,
        selectedBook: Book.mock
    )
    
    RoomCreationBookPickerView(
        viewModel: viewModel,
        coverAssetNames: Book.mockCoverAssetNames
    )
    .task { await viewModel.loadIfNeeded() }
}

#Preview("Empty Wishlist") {
    @Previewable @State var viewModel = RoomCreationViewModel(
        userID: AppUser.mocks[1].id,
        services: .mock
    )
    
    RoomCreationBookPickerView(
        viewModel: viewModel,
        coverAssetNames: Book.mockCoverAssetNames
    )
    .task { await viewModel.loadIfNeeded() }
}

#Preview("Search") {
    @Previewable @State var viewModel = RoomCreationViewModel(
        userID: AppUser.mock.id,
        services: .mock,
        selectionMode: .search
    )
    
    RoomCreationBookPickerView(
        viewModel: viewModel,
        coverAssetNames: Book.mockCoverAssetNames
    )
}

#Preview("Locked") {
    @Previewable @State var viewModel = RoomCreationViewModel(
        userID: AppUser.mock.id,
        services: .mock,
        selectedBook: Book.mock,
        bookSelectionPolicy: .locked
    )
    
    RoomCreationBookPickerView(
        viewModel: viewModel,
        coverAssetNames: Book.mockCoverAssetNames
    )
}


