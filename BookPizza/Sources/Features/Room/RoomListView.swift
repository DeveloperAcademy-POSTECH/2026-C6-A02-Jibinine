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
    @Environment(\.isDuoDevice) private var isDuoDevice
    @Environment(\.voiceOverLocalization) private var voiceOver
    @FocusState private var isSearchFocused: Bool
    @State private var isAddMenuPresented = false

    private let onOpenRoom: (String) -> Void
    private let onReadBook: (String) -> Void
    private let onCreateRoom: () -> Void
    private let onJoinWithCode: () -> Void
    /// 당겨서 새로고침. 다른 참여자의 진도·방 이름처럼 알림 없이 바뀌는 정보를 직접 갱신한다
    private let onRefresh: () async -> Void
    private let onRetryLoading: () -> Void
    /// 안 읽은 알림이 있는 방 (앱 알림함 기준). 카드의 종을 켠다
    /// - nil이면(프리뷰처럼 알림함이 없을 때) 카드 데이터에 들어 있는 값을 그대로 쓴다
    private let unreadRoomIDs: Set<String>?
    private let usesSidebarLayout: Bool
    private let selectedRoomID: String?

    init(
        viewModel: RoomListViewModel,
        onOpenRoom: @escaping (String) -> Void,
        onReadBook: @escaping (String) -> Void,
        onCreateRoom: @escaping () -> Void = {},
        onJoinWithCode: @escaping () -> Void = {},
        onRefresh: @escaping () async -> Void = {},
        onRetryLoading: @escaping () -> Void = {},
        unreadRoomIDs: Set<String>? = nil,
        usesSidebarLayout: Bool = false,
        selectedRoomID: String? = nil
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onOpenRoom = onOpenRoom
        self.onReadBook = onReadBook
        self.onCreateRoom = onCreateRoom
        self.onJoinWithCode = onJoinWithCode
        self.onRefresh = onRefresh
        self.onRetryLoading = onRetryLoading
        self.unreadRoomIDs = unreadRoomIDs
        self.usesSidebarLayout = usesSidebarLayout
        self.selectedRoomID = selectedRoomID
    }

    /// 데이터 연결 전 빈 목록을 단독으로 표시할 때 사용한다.
    /// 목록 → 상세 이동이 필요한 진입점에서는 RoomNavigationView를 사용한다.
    init() {
        self.init(viewModel: RoomListViewModel(cards: []), onOpenRoom: { _ in }, onReadBook: { _ in })
    }

    var body: some View {
        AppLayoutReader { layout in
            ZStack {
                roomListContent(layout: layout)
                    .phoneTabHeader("교환독서", anchorsAccessibilityTitle: true)
                    .allowsHitTesting(!isAddMenuPresented)
                    .accessibilityElement(children: .contain)
                    .accessibilityHidden(isAddMenuPresented)

                RoomListAddMenuView(
                    isPresented: $isAddMenuPresented,
                    onCreateRoom: onCreateRoom,
                    onJoinWithCode: onJoinWithCode,
                    usesSidebarLayout: usesSidebarLayout
                )
                .disabled(!viewModel.loadState.hasLoadedContent)
                // 목록과 메뉴를 같은 계층에서 정렬해 메뉴를 방 카드보다 먼저 탐색한다.
                .accessibilitySortPriority(1)
            }
            .overlayPreferenceValue(TabScreenTitleAccessibilityAnchor.self) { anchor in
                if let anchor, !isAddMenuPresented {
                    GeometryReader { geometry in
                        let frame = geometry[anchor].intersection(CGRect(origin: .zero, size: geometry.size))
                        if !frame.isEmpty {
                            // 스크롤되는 제목의 위치를 사용하되, 탐색 순서는 메뉴와 같은 계층에서 정한다.
                            Color.clear
                                .frame(width: frame.width, height: frame.height)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(accessibilityTitle)
                                .accessibilityAddTraits(.isHeader)
                                .accessibilitySortPriority(2)
                                .position(x: frame.midX, y: frame.midY)
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
            .accessibilityElement(children: .contain)
        }
        .background((usesSidebarLayout ? Color.surfaceEmphasized : RoomListStyle.background).ignoresSafeArea())
        .navigationTitle("교환독서")
        // 내비게이션 바를 숨기면 iPad 플로팅 탭 바가 놓일 자리가 없어 콘텐츠 위에 겹친다.
        // 투명한 바를 남겨 두면 탭 바가 그 줄에 들어가고, 당겨서 새로고침 스피너도 바 아래에 보인다.
        // 제목은 화면의 큰 제목(TabScreenTitle)만 보여주고 바의 제목은 지운다.
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
        .toolbar(AppLayout.isPhone ? .hidden : .visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .minimalNavigationBackButtonTitle()
        .onChange(of: isAddMenuPresented) { _, isPresented in
            if isPresented { isSearchFocused = false }
        }
        .onDisappear { isAddMenuPresented = false }
    }

    private var accessibilityTitle: String {
        AppLayout.isPhone && !isDuoDevice
            ? voiceOver("room.list.phoneTitle", "RETO, 교환독서")
            : voiceOver("tab.exchange", "교환독서")
    }

    private func roomListContent(layout: AppWindowLayout) -> some View {
        GeometryReader { geometry in
            let contentWidth = max(0, geometry.size.width - layout.horizontalPadding * 2)
            let columns = columns(for: contentWidth)
            let cardWidth = max(0, (contentWidth - CGFloat(columns.count - 1) * RoomListStyle.spacing) / CGFloat(columns.count))
            let showsHorizontalControls = usesSidebarLayout
                ? !dynamicTypeSize.isAccessibilitySize
                : (layout.usesCompactLayout ? !dynamicTypeSize.isAccessibilitySize : contentWidth >= 500)
            let controlsLayout = showsHorizontalControls
                ? AnyLayout(HStackLayout(spacing: usesSidebarLayout ? 8 : (layout.usesCompactLayout ? 12 : 20)))
                : AnyLayout(VStackLayout(alignment: .leading, spacing: 12))

            ScrollView {
                VStack(alignment: .leading, spacing: viewModel.visibleCards.isEmpty ? 32 : RoomListStyle.spacing) {
                    VStack(alignment: .leading, spacing: RoomListStyle.spacing) {
                        TabScreenTitle("교환독서", anchorsAccessibilityTitle: true)
                            // 스택 간격(16)이 제목 아래 간격(32)보다 작아서 차이만큼 더함
                            .padding(.bottom, AppLayout.isPhone && !isDuoDevice ? 0 : TabScreenLayout.titleSpacing - RoomListStyle.spacing)

                        controlsLayout {
                            statusFilter
                            searchField
                        }

                        if viewModel.hasSearchText && viewModel.loadState.hasLoadedContent {
                            Text("검색 결과 \(viewModel.visibleCards.count)개")
                                .font(Font.Pretendard.caption)
                                .foregroundStyle(Color.textSecondary)
                                .accessibilityLabel(voiceOver("room.list.search.count", "검색 결과 \(viewModel.visibleCards.count)개"))
                        }
                    }

                    if !viewModel.loadState.hasLoadedContent || viewModel.visibleCards.isEmpty {
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            if viewModel.loadState.hasLoadedContent {
                                emptyState
                            } else {
                                ListLoadPlaceholder(phase: viewModel.loadState.phase, onRetry: onRetryLoading)
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        LazyVGrid(columns: columns, alignment: .leading, spacing: RoomListStyle.spacing) {
                            ForEach(viewModel.visibleCards) { card in
                                RoomCardView(
                                    data: withUnreadState(card),
                                    availableWidth: cardWidth,
                                    onOpenRoom: onOpenRoom,
                                    onReadBook: onReadBook,
                                    usesSidebarLayout: usesSidebarLayout,
                                    isSelected: usesSidebarLayout && selectedRoomID == card.id
                                )
                            }
                        }
                    }
                }
                .tabScreenPadding()
                // 내용이 짧아도 실제 스크롤 영역을 채워, 헤더 아래 남은 공간에서 중앙에 놓는다.
                .frame(minHeight: viewModel.visibleCards.isEmpty ? geometry.size.height : nil, alignment: .topLeading)
                .frame(width: geometry.size.width, alignment: .topLeading)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable {
                // 새로고침 중 화면이 다시 그려지면 SwiftUI가 이 작업을 취소해 로딩이 중간에 끊긴다.
                // 별도 Task는 취소를 이어받지 않으므로 끝까지 불러오고, 그동안 스피너도 유지된다.
                await Task { await onRefresh() }.value
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // 플러스 버튼 영역을 먼저 제외해야 안쪽 GeometryReader가 실제 남은 높이를 받는다.
            Color.clear.frame(height: RoomListAddMenuView.reservedBottomSpace(
                for: layout, usesSidebarLayout: usesSidebarLayout
            ))
        }
    }

    /// 카드 목록은 방을 불러올 때 만들어지고, 알림은 실시간으로 바뀌므로 종 표시는 그릴 때마다 최신 값으로 넣는다
    private func withUnreadState(_ card: RoomCardDisplayData) -> RoomCardDisplayData {
        guard let unreadRoomIDs else { return card }
        var card = card
        card.hasUnreadNotifications = unreadRoomIDs.contains(card.id)
        return card
    }

    private var statusFilter: some View {
        Menu {
            Picker(selection: $viewModel.selectedFilter) {
                ForEach(RoomListFilter.allCases) { filter in
                    Text(filter.title)
                        .accessibilityLabel(Text(verbatim: filter.accessibilityTitle(using: voiceOver)))
                        .tag(filter)
                }
            } label: {
                Text("방 상태")
                    .accessibilityLabel(Text(verbatim: voiceOver("room.list.filter.title", "방 상태")))
            }
        } label: {
            HStack(spacing: 6) {
                Text(viewModel.selectedFilter.title)
                Image("chevron-down")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: usesSidebarLayout ? 14 : 18, height: usesSidebarLayout ? 14 : 18)
                    .accessibilityHidden(true)
            }
            .font(usesSidebarLayout ? Font.Pretendard.caption : Font.Pretendard.body)
            .foregroundStyle(RoomListStyle.accent)
            .padding(.horizontal, usesSidebarLayout ? 10 : 12)
            .frame(minHeight: usesSidebarLayout ? 44 : 48)
            .platformGlassEffect(interactive: true, in: .capsule)
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(voiceOver("room.list.filter.label", "방 상태 필터"))
        .accessibilityValue(viewModel.selectedFilter.accessibilityTitle(using: voiceOver))
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                if !usesSidebarLayout || viewModel.searchText.isEmpty {
                    Image("search")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(Color.iconAccent)
                        .frame(width: usesSidebarLayout ? 18 : 24, height: usesSidebarLayout ? 18 : 24)
                        .accessibilityHidden(true)
                }

                // placeholder는 화면에만 (VoiceOver는 아래 라벨만 읽게)
                TextField("", text: $viewModel.searchText)
                    .screenOnlyPlaceholder(
                        usesSidebarLayout ? "검색" : "책 제목 또는 방 이름 검색",
                        isShown: viewModel.searchText.isEmpty
                    )
                    .font(usesSidebarLayout ? Font.Pretendard.caption : Font.Pretendard.body)
                    .frame(minWidth: 0)
                    .foregroundStyle(Color.textPrimary)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .focused($isSearchFocused)
                    .accessibilityLabel(voiceOver("room.list.search.field", "책 제목 또는 방 이름 검색"))

                if usesSidebarLayout && !viewModel.searchText.isEmpty {
                    Button {
                        viewModel.searchText = ""
                        isSearchFocused = true
                    } label: {
                        Image("x")
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .foregroundStyle(Color.iconPrimary)
                            .frame(width: 14, height: 14)
                            .frame(width: 24, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(voiceOver("room.list.search.clear", "검색어 지우기"))
                }
            }
            .padding(.horizontal, usesSidebarLayout ? 10 : 16)
            .frame(minHeight: usesSidebarLayout ? 44 : 48)
            .frame(maxWidth: .infinity)
            .platformGlassEffect(in: .capsule)

            if !usesSidebarLayout && isSearchFocused {
                Button {
                    viewModel.searchText = ""
                    isSearchFocused = false
                } label: {
                    Image("x")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(.accent)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .frame(width: 48, height: 48)
                .contentShape(Circle())
                .platformGlassEffect(interactive: true, in: Circle())
                .accessibilityLabel(voiceOver("room.list.search.clear", "검색어 지우기"))
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var emptyState: some View {
        VStack(spacing: 20) {
            Image("firepot")
                .resizable()
                .scaledToFit()
                .frame(width: 114.014, height: 100)

            Text(viewModel.hasSearchText ? "검색 결과가 없어요." : viewModel.selectedFilter.emptyTitle)
                .font(Font.Pretendard.body)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 20)
                .accessibilityLabel(viewModel.hasSearchText
                    ? voiceOver("room.list.empty.search", "검색 결과가 없어요.")
                    : viewModel.selectedFilter.accessibilityEmptyTitle(using: voiceOver))
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    private func columns(for contentWidth: CGFloat) -> [GridItem] {
        let twoColumnWidth = RoomListStyle.minimumCardWidth * 2 + RoomListStyle.spacing
        let count = !usesSidebarLayout && !dynamicTypeSize.isAccessibilitySize && contentWidth >= twoColumnWidth ? 2 : 1
        return Array(repeating: GridItem(.flexible(minimum: 0), spacing: RoomListStyle.spacing, alignment: .top), count: count)
    }
}

private enum RoomListStyle {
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
                coverAssetNameForBook: { Book.mockCoverAssetNames[$0] }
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
