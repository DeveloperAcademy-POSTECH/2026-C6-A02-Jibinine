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
    @State private var selectedCharacter: RoomCardCharacter?
    @State private var swipeDirection = 1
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
            VStack(spacing: 16) {
                HStack {
                    pizzaBox
                    Spacer()
                    if layout.usesCompactLayout { NotificationBellButton() }
                }
                .frame(height: 44)
                HomeScreenLayout {
                    stableIntroduction
                        .onTapGesture { selectCharacter(nil); closePizzaBox() }
                    GeometryReader { center in
                        let coversOnly = AppLayout.isPhone || layout.isCompact || contentWidth < 1000
                            || center.size.height < 380 || dynamicTypeSize.isAccessibilitySize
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
                            // 추천 책은 무대 위에 겹친다. 선택 전후 무대 높이가 같아야 캐릭터 크기도 유지된다.
                            ZStack(alignment: .top) {
                                characterStage(coversOnly: false)
                                    .padding(.horizontal, -layout.horizontalPadding)
                                if let selectedCharacter {
                                    recommendations(for: selectedCharacter, availableWidth: contentWidth, coversOnly: false)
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
            .padding(.top, 12)
            .padding(.bottom, 16)
            .frame(width: layout.width, height: geometry.size.height)
            .background { selectionBackground }
            .environment(\.appWindowLayout, layout)
        }
        .toolbar(.hidden, for: .navigationBar)
        .background((selectedCharacter?.homeBackgroundColor ?? Color.surfaceCanvas).ignoresSafeArea())
        .minimalNavigationBackButtonTitle()
        .onDisappear { showsPizzas = false }
        .onChange(of: isActive) { _, active in
            if !active { showsPizzas = false }
        }
    }

    private var pizzaBox: some View {
        HomePizzaBoxView(isExpanded: $showsPizzas, hasPizzas: !viewModel.completedRooms.isEmpty,
                         pizzaCount: viewModel.completedRooms.count, opensSideways: true)
            .frame(width: 44, height: 46)
            .anchorPreference(key: HomeLaunchTargetsKey.self, value: .bounds) { ["box": HomeLaunchTarget(bounds: $0)] }
            .opacity(launch?.isPresenting == true ? 0 : 1)
            .popover(isPresented: $showsPizzas, arrowEdge: .top) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("함께 구운 피자")
                        .font(Font.Pretendard.headline).foregroundStyle(Color.textPrimary)
                    Text("교환독서 방에서 모두가 책을 끝까지 읽으면, 함께 구운 피자가 한 판씩 쌓여요.")
                        .font(Font.Pretendard.bodySmall).foregroundStyle(Color.textSecondary)
                    if !viewModel.loadState.hasLoadedContent {
                        ListLoadPlaceholder(phase: viewModel.loadState.phase, onRetry: onRetryLoading)
                    } else if viewModel.completedRooms.isEmpty {
                        Text(currentUser == nil ? "로그인하고 교환독서를 시작해요." : "아직 함께 구운 피자가 없어요.")
                            .font(Font.Pretendard.bodySmall).foregroundStyle(Color.textAccent)
                    } else {
                        HomeCompletedPizzasView(rooms: viewModel.completedRooms, pizzaDiameter: 80,
                                               maximumHeight: 240, maximumWidth: 240,
                                               coverAssetName: coverAssetNameForRoom) { roomID in
                            showsPizzas = false
                            onOpenRoom(roomID)
                        }
                    }
                }
                .padding(20).frame(width: 280)
                .fixedSize(horizontal: false, vertical: true)
                .presentationCompactAdaptation(.popover)
                .presentationBackground(Color.surfaceEmphasized)
                .presentationCornerRadius(20)
                .accessibilityAction(.escape) { showsPizzas = false }
            }
    }

    private var selectionBackground: some View {
        Color.clear.contentShape(Rectangle())
            .onTapGesture { selectCharacter(nil); closePizzaBox() }
            .accessibilityHidden(true)
    }

    private func closePizzaBox() {
        withAnimation(reduceMotion ? nil : .spring(response: 0.65, dampingFraction: 0.9)) { showsPizzas = false }
    }

    private var characterBottomPadding: CGFloat { AppLayout.isPhone ? 40 : 0 }

    private func characterStage(coversOnly: Bool, recommendationHeight: CGFloat? = nil) -> some View {
        HomeCharacterStage(selection: Binding(get: { selectedCharacter }, set: selectCharacter),
                           isActive: isActive, usesCompactLayout: coversOnly, recommendationHeight: recommendationHeight,
                           onBackgroundTap: closePizzaBox)
            .padding(.bottom, characterBottomPadding)
            .simultaneousGesture(characterSwipe)
    }

    private func recommendations(for character: RoomCardCharacter, availableWidth: CGFloat, coversOnly: Bool,
                                 maximumCoverHeight: CGFloat? = nil) -> some View {
        HomeRecommendationsView(character: character, availableWidth: availableWidth, coversOnly: coversOnly,
                                userID: currentUser?.id, services: services,
                                coverAssetName: coverAssetNameForBook,
                                characterTransition: characterTransition, maximumCoverHeight: maximumCoverHeight)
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
        Group {
            if !viewModel.loadState.hasLoadedContent {
                ListLoadPlaceholder(phase: viewModel.loadState.phase, onRetry: onRetryLoading)
            } else {
                HomeExchangeStatusBar(roomCount: viewModel.readingRooms.count, isGuest: currentUser == nil) {
                    if currentUser == nil { onCreateRoom() }
                    else { selectTab(.exchange) }
                }
            }
        }
    }
}

/// 본문은 스크롤하지 않고, 제목과 상태 바를 측정한 나머지 높이를 캐릭터에게 준다.
private struct HomeScreenLayout: Layout {
    private let spacing: CGFloat = 16
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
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
        let centerHeight = max(0, bounds.height - title.height - status.height - spacing * 2)
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: width, height: title.height))
        subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + title.height + spacing), anchor: .topLeading,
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
