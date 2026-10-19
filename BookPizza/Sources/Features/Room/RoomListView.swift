//
//  RoomListView.swift
//  BookPizza
//
//  Created by kosoobin on 10/6/26.
//

import SwiftUI

/// 교환독서 탭 (방 리스트)
struct RoomListView: View {
    @State private var viewModel: RoomListViewModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FocusState private var isSearchFocused: Bool
    @State private var isAddMenuPresented = false

    private let onOpenRoom: (String) -> Void
    private let onReadBook: (String) -> Void
    private let onCreateRoom: () -> Void
    private let onJoinWithCode: () -> Void

    init(
        viewModel: RoomListViewModel,
        onOpenRoom: @escaping (String) -> Void,
        onReadBook: @escaping (String) -> Void,
        onCreateRoom: @escaping () -> Void = {},
        onJoinWithCode: @escaping () -> Void = {}
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onOpenRoom = onOpenRoom
        self.onReadBook = onReadBook
        self.onCreateRoom = onCreateRoom
        self.onJoinWithCode = onJoinWithCode
    }

    /// 데이터 연결 전 빈 목록을 단독으로 표시할 때 사용한다.
    /// 목록 → 상세 이동이 필요한 진입점에서는 RoomNavigationView를 사용한다.
    init() {
        self.init(viewModel: RoomListViewModel(), onOpenRoom: { _ in }, onReadBook: { _ in })
    }

    var body: some View {
        ZStack {
            roomListContent
                .allowsHitTesting(!isAddMenuPresented)
                .accessibilityHidden(isAddMenuPresented)

            // TODO: 생성 화면과 초대 코드 참여 흐름이 준비되면 앱 진입점에서 두 동작을 주입한다.
            RoomListAddMenuView(
                isPresented: $isAddMenuPresented,
                onCreateRoom: onCreateRoom,
                onJoinWithCode: onJoinWithCode
            )
        }
        .background(RoomListStyle.background.ignoresSafeArea())
        .navigationTitle("교환독서")
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: isAddMenuPresented) { _, isPresented in
            if isPresented { isSearchFocused = false }
        }
        .onDisappear { isAddMenuPresented = false }
    }

    private var roomListContent: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: RoomListStyle.spacing) {
                    Text("교환독서")
                        .font(Font.Pretendard.display)
                        .tracking(-0.56)
                        .foregroundStyle(Color.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.bottom, 16)

                    HStack(spacing: 20) {
                        statusFilter
                        searchField
                    }

                    if viewModel.hasSearchText {
                        Text("검색 결과 \(viewModel.visibleCards.count)개")
                            .font(Font.Pretendard.caption)
                            .foregroundStyle(Color.textSecondary)
                    }

                    if viewModel.visibleCards.isEmpty {
                        emptyState
                    } else {
                        LazyVGrid(columns: columns(for: geometry.size.width), alignment: .leading, spacing: RoomListStyle.spacing) {
                            ForEach(viewModel.visibleCards) { card in
                                RoomCardView(data: card, onOpenRoom: onOpenRoom, onReadBook: onReadBook)
                            }
                        }
                    }
                }
                .padding(.horizontal, RoomListStyle.horizontalPadding)
                .padding(.vertical, RoomListStyle.spacing)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                // 목록 끝까지 스크롤했을 때 마지막 카드가 플러스 버튼에 가려지지 않게 한다.
                Color.clear.frame(height: RoomListAddMenuView.reservedBottomSpace)
            }
        }
    }

    private var statusFilter: some View {
        Menu {
            Picker("방 상태", selection: $viewModel.selectedFilter) {
                ForEach(RoomListFilter.allCases) { filter in
                    Text(filter.title).tag(filter)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(viewModel.selectedFilter.title)
                Image("chevron-down")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 18, height: 18)
                    .accessibilityHidden(true)
            }
            .font(Font.Pretendard.body)
            .foregroundStyle(RoomListStyle.accent)
            .padding(.horizontal, 12)
            .frame(minHeight: 48)
            .glassEffect(.regular.interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel("방 상태 필터")
        .accessibilityValue(viewModel.selectedFilter.title)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image("search")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(Color.iconPrimary)
                    .frame(width: 24, height: 24)
                    .accessibilityHidden(true)

                TextField(
                    "책 제목 또는 방 이름 검색",
                    text: $viewModel.searchText,
                    prompt: Text("책 제목 또는 방 이름 검색").foregroundStyle(Color.textTertiary)
                )
                    .font(Font.Pretendard.body)
                    .foregroundStyle(Color.textPrimary)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .focused($isSearchFocused)
                    .accessibilityLabel("책 제목 또는 방 이름 검색")
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .glassEffect(.regular, in: .capsule)

            if !viewModel.searchText.isEmpty {
                Button {
                    viewModel.searchText = ""
                    isSearchFocused = true
                } label: {
                    Image("x")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(Color.iconPrimary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .accessibilityLabel("검색어 지우기")
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if viewModel.hasSearchText {
            emptyStateContent(
                title: "검색 결과가 없어요.",
                description: "검색어나 상태 필터를 바꿔 보세요.",
                icon: "search"
            )
        } else if !viewModel.cards.isEmpty, viewModel.selectedFilter != .all {
            emptyStateContent(
                title: viewModel.selectedFilter.emptyTitle,
                description: "다른 상태의 방도 확인해 보세요.",
                icon: "book"
            )
        } else {
            emptyStateContent(
                title: "표시할 교환독서 방이 없어요.",
                description: "새로운 교환독서를 시작해 보세요.",
                icon: "book"
            )
        }
    }

    private func emptyStateContent(title: String, description: String, icon: String) -> some View {
        VStack(spacing: 16) {
            Image(icon)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(Color.iconSecondary)
                .frame(width: 48, height: 48)
                .accessibilityHidden(true)
            VStack(spacing: 8) {
                Text(title)
                    .font(Font.Pretendard.title)
                    .foregroundStyle(Color.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(description)
                    .font(Font.Pretendard.body)
                    .foregroundStyle(Color.textSecondary)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, minHeight: 240)
    }

    private func columns(for width: CGFloat) -> [GridItem] {
        let contentWidth = max(0, width - RoomListStyle.horizontalPadding * 2)
        let twoColumnWidth = RoomListStyle.minimumCardWidth * 2 + RoomListStyle.spacing
        let count = !dynamicTypeSize.isAccessibilitySize && contentWidth >= twoColumnWidth ? 2 : 1
        return Array(repeating: GridItem(.flexible(), spacing: RoomListStyle.spacing, alignment: .top), count: count)
    }
}

private enum RoomListStyle {
    static let horizontalPadding: CGFloat = 32
    static let spacing: CGFloat = 16
    /// 카드 내부의 가로 콘텐츠 447pt와 좌우 여백 40pt를 합친 최소 너비.
    static let minimumCardWidth: CGFloat = 487
    static let background = Color.surfaceCanvas
    static let accent = Color.textAccent
}

private struct RoomListPreview: View {
    @State private var viewModel = RoomListViewModel(cards: RoomListPreviewData.cards)
    @State private var lastAction = "버튼을 눌러 전달되는 방 ID를 확인하세요."
    @State private var services = RoomListPreviewData.makeServices()
    @State private var previewSessionID = UUID()

    init() {
        RoomPreviewFonts.registerIfNeeded()
    }

    var body: some View {
        VStack(spacing: 0) {
            RoomNavigationView(
                listViewModel: viewModel,
                userId: AppUser.mock.id,
                services: services,
                detailForRoom: { RoomListPreviewData.detail(for: $0) },
                coverAssetNameForBook: { Book.mockCoverAssetNames[$0] },
                onReadBook: { lastAction = "책 읽기: \($0)" },
                onWriteReview: { lastAction = "책 리뷰: \($0)" },
                onOpenAllDiscussions: { lastAction = "대화 전체보기: \($0)" },
                onOpenDiscussion: { lastAction = "대화: \($0) · \($1)쪽" },
                onCreateRoom: { lastAction = "새 방 만들기 선택" }
            )
            .id(previewSessionID)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // 안내 바는 이동 스택 밖에 두어 설정 화면의 하단 버튼을 가리지 않게 한다.
            HStack {
                Text(lastAction)
                Spacer()
                Menu("Preview 데이터") {
                    Button("방 목록") { resetPreview(cards: RoomListPreviewData.cards) }
                    Button("완독 방 없는 목록") {
                        resetPreview(cards: RoomListPreviewData.cards.filter { $0.status != .finished })
                    }
                    Button("빈 목록") {
                        viewModel.searchText = ""
                        viewModel.selectedFilter = .all
                        resetPreview(cards: [])
                    }
                }
            }
            .font(Font.Pretendard.caption)
            .padding()
            .frame(maxWidth: .infinity)
            .background(.regularMaterial)
        }
        .environment(\.services, services)
    }

    private func resetPreview(cards: [RoomCardDisplayData]) {
        services = RoomListPreviewData.makeServices()
        viewModel.updateCards(cards)
        // 설정 화면이 이전 Mock Service를 보관하지 않도록 목록 이동 상태도 초기화한다.
        previewSessionID = UUID()
    }
}

#Preview("방 목록 · 세로", traits: .portrait) {
    RoomListPreview()
}

#Preview("방 목록 · 가로", traits: .landscapeRight) {
    RoomListPreview()
}
