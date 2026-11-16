//
//  HomeView.swift
//  BookPizza
//
//  Created by kosoobin on 10/6/26.
//

import SwiftUI

/// 홈 탭. 다른 담당 화면으로의 이동은 호출하는 쪽에서 연결한다.
struct HomeView: View {
    @Environment(HomeLaunchState.self) private var launch: HomeLaunchState?
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.selectTab) private var selectTab
    @Environment(\.services) private var services
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var viewModel: HomeViewModel
    @State private var showsPizzas = false
    @State private var showsShakePizzaToast = false
    @State private var showsReadingActions = false
    @State private var selectedCharacter: RoomCardCharacter?
    @State private var swipeDirection = 1
    @State private var recommendationHeights: [Int: CGFloat] = [:]
    private let isActive: Bool
    private let coverAssetNameForBook: (String) -> String?
    private let currentUser: AppUser?
    private let coverAssetNameForRoom: (String) -> String?
    private let onReadBook: (String) -> Void
    private let onOpenRoom: (String) -> Void
    private let onCreateRoom: () -> Void
    private let onJoinWithCode: () -> Void
    /// 당겨서 새로고침. 다른 참여자의 진도·방 이름처럼 알림 없이 바뀌는 정보를 직접 갱신한다
    private let onRefresh: () async -> Void
    private let onRetryLoading: () -> Void

    // 화면 이동이 필요한 호출부에서는 HomeNavigationView를 사용한다.
    init(
        viewModel: HomeViewModel,
        currentUser: AppUser? = nil,
        initialCharacter: RoomCardCharacter? = nil,
        isActive: Bool = true,
        coverAssetNameForBook: @escaping (String) -> String? = { _ in nil },
        coverAssetNameForRoom: @escaping (String) -> String? = { _ in nil },
        onReadBook: @escaping (String) -> Void = { _ in },
        onOpenRoom: @escaping (String) -> Void = { _ in },
        onCreateRoom: @escaping () -> Void = {},
        onJoinWithCode: @escaping () -> Void = {},
        onRefresh: @escaping () async -> Void = {},
        onRetryLoading: @escaping () -> Void = {}
    ) {
        self.isActive = isActive
        _selectedCharacter = State(initialValue: initialCharacter)
        self.coverAssetNameForBook = coverAssetNameForBook
        self.currentUser = currentUser
        _viewModel = State(initialValue: viewModel)
        self.coverAssetNameForRoom = coverAssetNameForRoom
        self.onReadBook = onReadBook
        self.onOpenRoom = onOpenRoom
        self.onCreateRoom = onCreateRoom
        self.onJoinWithCode = onJoinWithCode
        self.onRefresh = onRefresh
        self.onRetryLoading = onRetryLoading
    }

    /// Service 연결 전 앱에서는 목업 방을 노출하지 않고 빈 상태로 시작한다.
    init() {
        self.init(viewModel: HomeViewModel(roomsByRecentReading: []))
    }

    var body: some View {
        GeometryReader { geometry in
            let layout = AppWindowLayout(width: geometry.size.width)
            let contentWidth = max(0, layout.width - layout.horizontalPadding * 2)
            let pizzaBoxWidth: CGFloat = AppLayout.isPhone ? 44 : (layout.width < 500 ? 56 : 64)
            let pizzaBoxHeight = pizzaBoxWidth * 46 / 44
            let fullInformation = !AppLayout.isPhone && layout.width >= 500
            let rows = geometry.size.height >= geometry.size.width || contentWidth < 900
            let measuredBookHeight = recommendationHeights[Int(contentWidth)] ?? (rows ? 378 : 165)
            let centerMinimum: CGFloat = fullInformation ? measuredBookHeight + (rows ? 300 : 240) + 24 : 0
            ScrollView(.vertical) {
                // 로고·알림 줄과 본문 사이: iPhone·좁은 창 20 (다른 탭의 고정 헤더와 같음)
                VStack(spacing: layout.usesCompactLayout ? TabScreenLayout.headerContentSpacing : 16) {
                    HStack {
                        pizzaBox(width: pizzaBoxWidth, height: pizzaBoxHeight)
                        Spacer()
                        if layout.usesCompactLayout { NotificationBellButton() }
                    }
                    .frame(height: AppLayout.isPhone ? 44 : pizzaBoxHeight)
                    HomeScreenLayout(titleSpacing: geometry.size.width > geometry.size.height ? 32 : 20,
                                     minimumCenterHeight: centerMinimum,
                                     minimumHeight: max(0, geometry.size.height - pizzaBoxHeight - 44)) {
                        stableIntroduction
                            .onTapGesture { selectCharacter(nil); closePizzaBox() }
                        GeometryReader { center in
                            let coversOnly = AppLayout.isPhone || layout.width < 500
                            if coversOnly {
                                ZStack(alignment: .top) {
                                    characterStage(coversOnly: true, recommendationHeight: min(HomeRecommendationLayout.coverHeight(availableWidth: contentWidth, isPhone: AppLayout.isPhone), max(44, (center.size.height - characterBottomPadding) * 0.38)) + 16)
                                        .padding(.horizontal, -layout.horizontalPadding)
                                    if let selectedCharacter {
                                        recommendations(for: selectedCharacter, availableWidth: center.size.width, coversOnly: true,
                                                        maximumCoverHeight: max(44, (center.size.height - characterBottomPadding) * 0.38))
                                            .padding(.top, 8)
                                            .transition(.opacity)
                                    }
                                }
                            } else {
                                let bookHeight = measuredBookHeight
                                ZStack(alignment: .top) {
                                    // 책은 상단 영역 안에서만 표시하되, 물리 공간은 중앙 전체를 사용한다.
                                    characterStage(coversOnly: center.size.width < 1000, recommendationHeight: bookHeight)
                                        .frame(width: center.size.width + layout.horizontalPadding * 2, height: center.size.height)
                                        .clipped()
                                        .frame(width: center.size.width)
                                    if let selectedCharacter {
                                        recommendations(for: selectedCharacter, availableWidth: center.size.width, coversOnly: false,
                                                        usesRows: rows, informationCoverHeight: rows ? 110 : 140)
                                            .fixedSize(horizontal: false, vertical: true)
                                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                                                let key = Int(contentWidth)
                                                if height > (recommendationHeights[key] ?? 0) + 1 {
                                                    recommendationHeights[key] = height
                                                }
                                            }
                                            .accessibilityIdentifier("home.recommendationList")
                                            .transition(.opacity)
                                    }
                                }

                            }
                        }
                        .contentShape(Rectangle())
                        .accessibilityAction(named: Text(voiceOver("home.character.next", "다음 캐릭터"))) { moveCharacter(by: 1) }
                        .accessibilityAction(named: Text(voiceOver("home.character.previous", "이전 캐릭터"))) { moveCharacter(by: -1) }
                        footer(availableWidth: contentWidth)
                    }
                }
                .padding(.horizontal, layout.horizontalPadding)
                // 밀어 넣은 화면의 뒤로가기 버튼과 같은 높이 (iPhone은 시스템 툴바 자리)
                .padding(.top, NavigationHeaderMetrics.topSpacing)
                .padding(.bottom, 16)
                .frame(width: layout.width)
                // 내용이 화면보다 짧아도 위에서부터 그린다 (가운데 정렬이면 로고·알림 줄이 다른 탭보다 내려간다)
                .frame(minHeight: geometry.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDisabled(AppLayout.isPhone)
            .background { selectionBackground }
            .accessibilityHidden(showsReadingActions)
            .overlayPreferenceValue(HomePizzaBoxAnchorKey.self) { anchor in
                GeometryReader { overlay in
                    if showsPizzas, let anchor {
                        let box = overlay[anchor]
                        HomePizzaTray(rooms: viewModel.completedRooms, isGuest: currentUser == nil,
                                      box: box, availableSize: overlay.size, coverAssetName: coverAssetNameForRoom) { roomID in
                            closePizzaBox()
                            onOpenRoom(roomID)
                        }
                    }
                }

            }
            .onPreferenceChange(HomeShakePizzaToastKey.self) { showsShakePizzaToast = $0 }
            .overlayPreferenceValue(HomeExchangeStatusAnchor.self) { anchor in
                GeometryReader { overlay in
                    VStack {
                        Spacer(minLength: 0)
                        if showsShakePizzaToast, let anchor {
                            Text("피자를 누르면 토핑이 다시 흩어져요")
                                .font(Font.Pretendard.caption)
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)
                                .padding(12)
                                .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 12))
                                .padding(.horizontal, 16)
                                .transition(.opacity)
                                .padding(.bottom, max(0, overlay.size.height - overlay[anchor].minY + 8))
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .allowsHitTesting(false)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: showsShakePizzaToast)
            }
            .overlayPreferenceValue(HomeExchangeStatusAnchor.self) { anchor in
                GeometryReader { menu in
                    if showsReadingActions, let anchor {
                        HomeReadingActionsMenu(anchor: menu[anchor], availableSize: menu.size,
                                               onClose: { showsReadingActions = false },
                                               onCreate: onCreateRoom, onJoin: onJoinWithCode)
                    }
                }
            }
            .environment(\.appWindowLayout, layout)
        }
        .toolbar(.hidden, for: .navigationBar)
        .background((selectedCharacter?.homeBackgroundColor ?? Color.surfaceCanvas).ignoresSafeArea())
        .minimalNavigationBackButtonTitle()
        .onDisappear { showsPizzas = false; showsReadingActions = false }
        .onChange(of: isActive) { _, active in
            if !active { showsPizzas = false; showsReadingActions = false }
        }
    }

    private func pizzaBox(width: CGFloat, height: CGFloat) -> some View {
        HomePizzaBoxView(isExpanded: $showsPizzas, hasPizzas: !viewModel.completedRooms.isEmpty,
                         pizzaCount: viewModel.completedRooms.count, opensSideways: true)
            .frame(width: width, height: height)
            .anchorPreference(key: HomeLaunchTargetsKey.self, value: .bounds) { ["box": HomeLaunchTarget(bounds: $0)] }
            .opacity(launch?.isPresenting == true ? 0 : 1)
            .disabled(!viewModel.loadState.hasLoadedContent)
    }

    private var selectionBackground: some View {
        Color.clear.contentShape(Rectangle())
            .onTapGesture { selectCharacter(nil); closePizzaBox() }
            .accessibilityHidden(true)
    }

    private func closePizzaBox() {
        withAnimation(reduceMotion ? nil : .spring(response: 0.65, dampingFraction: 0.9)) { showsPizzas = false }
    }

    private var characterBottomPadding: CGFloat { AppLayout.isPhone ? 40 : 16 }

    private func characterStage(coversOnly: Bool, recommendationHeight: CGFloat? = nil) -> some View {
        HomeCharacterStage(selection: Binding(get: { selectedCharacter }, set: selectCharacter),
                           isActive: isActive, usesCompactLayout: coversOnly, recommendationHeight: recommendationHeight,
                           onBackgroundTap: closePizzaBox)
            .padding(.bottom, characterBottomPadding)
            .simultaneousGesture(characterSwipe)
    }

    private func recommendations(for character: RoomCardCharacter, availableWidth: CGFloat, coversOnly: Bool,
                                 maximumCoverHeight: CGFloat? = nil, usesRows: Bool = false,
                                 informationCoverHeight: CGFloat = 165) -> some View {
        HomeRecommendationsView(character: character, availableWidth: availableWidth, coversOnly: coversOnly,
                                userID: currentUser?.id, services: services,
                                coverAssetName: coverAssetNameForBook,
                                characterTransition: characterTransition, maximumCoverHeight: maximumCoverHeight,
                                usesRows: usesRows, informationCoverHeight: informationCoverHeight)
            .simultaneousGesture(characterSwipe)
    }

    private var characterTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .move(edge: swipeDirection > 0 ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: swipeDirection > 0 ? .leading : .trailing).combined(with: .opacity)
        )
    }

    private var characterSwipe: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                guard let offset = HomeCharacterNavigation.swipeOffset(translation: value.translation) else { return }
                moveCharacter(by: offset)
            }
    }

    private func moveCharacter(by offset: Int) {
        guard let selectedCharacter else { return }
        swipeDirection = offset
        selectCharacter(HomeCharacterNavigation.neighbor(of: selectedCharacter, offset: offset))
    }

    private func selectCharacter(_ character: RoomCardCharacter?) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.88)) {
            selectedCharacter = character
        }
    }

    /// 게스트와 닉네임이 비어 있는 프로필에는 이름을 붙이지 않는다.
    private var introductionMessage: String {
        "마음에 드는 토핑을 눌러 추천 책을 만나보세요."
    }

    /// 글이 가장 긴 캐릭터의 높이까지 미리 확보해 선택·스와이프 때 아래 영역이 움직이지 않게 한다.
    private var stableIntroduction: some View {
        ZStack(alignment: .topLeading) {
            ForEach(RoomCardCharacter.homeDisplayOrder, id: \.self) { character in
                introduction(for: character).hidden().accessibilityHidden(true)
            }
            introduction(for: nil).hidden().accessibilityHidden(true)
            introduction(for: selectedCharacter)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func introduction(for character: RoomCardCharacter?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if let character {
                    Image(character.homeTitleIconAssetName).resizable().scaledToFit()
                        .frame(width: 30, height: 30).accessibilityHidden(true)
                }
                Text(character?.homeContent.title ?? "오늘은 어떤 이야기를 맛볼까요?")
                    .id(character)
                    .transition(.opacity)
                    .font(Font.Pretendard.display).tracking(-0.56)
                    .lineLimit(2)
                    .foregroundStyle(character?.homeAccentColor ?? Color.textPrimary)
                    .accessibilityAddTraits(.isHeader)
            }
            Text(character?.homeContent.subtitle ?? introductionMessage)
                .id(character)
                .transition(.opacity)
                .font(Font.Pretendard.body)
                .lineLimit(3)
                .foregroundStyle(character == nil ? Color.textTertiary : Color.textPrimary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func footer(availableWidth: CGFloat) -> some View {
        HomeExchangeStatusBar(roomCount: viewModel.readingRooms.count, isGuest: currentUser == nil,
                              loadPhase: viewModel.loadState.hasLoadedContent ? nil : viewModel.loadState.phase) {
            if !viewModel.loadState.hasLoadedContent { onRetryLoading() }
            else if currentUser == nil { onCreateRoom() }
            else if viewModel.readingRooms.isEmpty {
                closePizzaBox()
                showsReadingActions = true
            } else { selectTab(.exchange) }
        }
        .anchorPreference(key: HomeExchangeStatusAnchor.self, value: .bounds) { $0 }
    }
}

/// 책 목록을 펼칠 최소 높이를 확보하고, 화면이 부족하면 상위 홈 스크롤에 높이를 전달한다.
private struct HomeScreenLayout: Layout {
    var titleSpacing: CGFloat = 20
    var minimumCenterHeight: CGFloat = 0
    var minimumHeight: CGFloat = 0
    private let spacing: CGFloat = 16
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        guard subviews.count == 3 else { return proposal.replacingUnspecifiedDimensions() }
        let title = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
        let status = subviews[2].sizeThatFits(ProposedViewSize(width: width, height: nil))
        let required = title.height + titleSpacing + minimumCenterHeight + spacing + status.height
        return CGSize(width: width, height: max(minimumHeight, required))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let width = bounds.width
        if bounds.height < 360 {
            let status = subviews[2].sizeThatFits(ProposedViewSize(width: width, height: nil))
            let height = max(0, bounds.height - status.height - spacing)
            let titleWidth = width * 0.36
            subviews[0].place(at: bounds.origin, anchor: .topLeading,
                              proposal: ProposedViewSize(width: titleWidth, height: height))
            subviews[1].place(at: CGPoint(x: bounds.minX + titleWidth + spacing, y: bounds.minY), anchor: .topLeading,
                              proposal: ProposedViewSize(width: width - titleWidth - spacing, height: height))
            subviews[2].place(at: CGPoint(x: bounds.minX, y: bounds.maxY - status.height), anchor: .topLeading,
                              proposal: ProposedViewSize(width: width, height: status.height))
            return
        }
        let title = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
        let status = subviews[2].sizeThatFits(ProposedViewSize(width: width, height: nil))
        let centerHeight = max(0, bounds.height - title.height - status.height - titleSpacing - spacing)
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: width, height: title.height))
        subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + title.height + titleSpacing), anchor: .topLeading,
                          proposal: ProposedViewSize(width: width, height: centerHeight))
        subviews[2].place(at: CGPoint(x: bounds.minX, y: bounds.maxY - status.height), anchor: .topLeading,
                          proposal: ProposedViewSize(width: width, height: status.height))
    }
}

private struct HomePreview: View {
    @State private var viewModel = HomeViewModel(roomsByRecentReading: HomePreviewData.allRooms)
    @State private var services = HomePreviewData.makeServices(cards: HomePreviewData.allRooms)
    @State private var previewSessionID = UUID()

    init() {
        RoomPreviewFonts.registerIfNeeded()
    }

    var body: some View {
        VStack(spacing: 0) {
            HomeNavigationView(
                viewModel: viewModel,
                userId: AppUser.mock.id,
                services: services,
                coverAssetNameForRoom: { HomePreviewData.coverAssetName(for: $0) },
                coverAssetNameForBook: { Book.mockCoverAssetNames[$0] }
            )
            .id(previewSessionID)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Menu("Preview 상태") {
                Button("진행 중 · 완독 피자 있음") {
                    resetPreview(cards: HomePreviewData.allRooms)
                }
                Button("진행 중 · 완독 피자 없음") {
                    resetPreview(cards: HomePreviewData.rooms)
                }
                Button("완독한 방만 있음") {
                    resetPreview(cards: HomePreviewData.completedRooms)
                }
                Button("완독 피자 13개") {
                    resetPreview(cards: HomePreviewData.rooms + HomePreviewData.manyCompletedRooms)
                }
                Button("빈 상태") {
                    resetPreview(cards: [])
                }
            }
            .font(Font.Pretendard.caption)
            .padding(8)
        }
        .environment(BookDetailOverlayCoordinator())
        .preferredColorScheme(.light)
    }

    private func resetPreview(cards: [RoomCardDisplayData]) {
        viewModel.updateRooms(roomsByRecentReading: cards)
        services = HomePreviewData.makeServices(cards: cards)
        // 상세·설정이 이전 Mock 저장소를 계속 보관하지 않도록 이동 상태도 새로 만든다.
        previewSessionID = UUID()
    }
}

#Preview("홈 · 세로", traits: .portrait) {
    HomePreview()
}

#Preview("홈 · 가로", traits: .landscapeRight) {
    HomePreview()
}
