//
//  HomeView.swift
//  BookPizza
//
//  Created by kosoobin on 10/6/26.
//

import SwiftUI

/// 홈 탭. 다른 담당 화면으로의 이동은 호출하는 쪽에서 연결한다.
struct HomeView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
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
            let coversOnly = HomeRecommendationLayout.usesCoverOnly(isPhone: AppLayout.isPhone, isCompactWindow: layout.isCompact)
                && !dynamicTypeSize.isAccessibilitySize
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 24) {
                        if coversOnly {
                            stableIntroduction
                        } else {
                            introduction(for: selectedCharacter)
                        }

                        if coversOnly {
                            // 표지는 선택 후 같은 무대 위에 겹쳐 표시한다. 초기 화면에 빈 표지 자리를 남기지 않는다.
                            ZStack(alignment: .top) {
                                characterStage(coversOnly: true)
                                    .padding(.horizontal, -layout.horizontalPadding)
                                if let selectedCharacter {
                                    recommendations(for: selectedCharacter, availableWidth: contentWidth, coversOnly: true)
                                        .padding(.top, 8)
                                        .transition(.opacity)
                                }
                            }
                            .frame(height: HomeRecommendationLayout.stageHeight(containerWidth: layout.width,
                                                                                coversOnly: true,
                                                                                isSelected: selectedCharacter != nil,
                                                                                availableHeight: geometry.size.height,
                                                                                isPhone: AppLayout.isPhone))
                        } else {
                            if let selectedCharacter {
                                recommendations(for: selectedCharacter, availableWidth: contentWidth, coversOnly: false)
                                    .padding(.top, 24)
                                    .transition(.opacity)
                                if dynamicTypeSize.isAccessibilitySize {
                                    Text(selectedCharacter.homeContent.speech)
                                        .font(.body)
                                        .foregroundStyle(Color.textPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .accessibilityIdentifier("home.speech")
                                }
                            }
                            Spacer(minLength: 0)
                            characterStage(coversOnly: false)
                                .frame(height: HomeRecommendationLayout.stageHeight(containerWidth: layout.width,
                                                                                    coversOnly: false,
                                                                                    isSelected: selectedCharacter != nil))
                                .padding(.horizontal, -layout.horizontalPadding)
                        }
                    }
                    .contentShape(Rectangle())
                    .accessibilityAction(named: Text(voiceOver("home.character.next", "다음 캐릭터"))) { moveCharacter(by: 1) }
                    .accessibilityAction(named: Text(voiceOver("home.character.previous", "이전 캐릭터"))) { moveCharacter(by: -1) }

                    if showsPizzas && viewModel.completedRooms.isEmpty && dynamicTypeSize.isAccessibilitySize {
                        Text(currentUser == nil ? "로그인하고 교환독서를 시작해요." : "아직 함께 구운 피자가 없어요.")
                            .font(Font.Pretendard.body)
                            .foregroundStyle(Color.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    footer(availableWidth: contentWidth, matchesBoxHeight: !AppLayout.isPhone && geometry.size.width > geometry.size.height)
                        .zIndex(3)
                }
                .padding(.horizontal, layout.horizontalPadding)
                .padding(.vertical, TabScreenLayout.verticalPadding)
                .frame(width: layout.width)
                .frame(minHeight: geometry.size.height, alignment: .topLeading)
            }
            .scrollDisabled(showsPizzas)
            // 새로고침은 본문에만 적용하고, 아래의 피자 오버레이에는 전달하지 않는다.
            .refreshable { await Task { await onRefresh() }.value }
            .overlayPreferenceValue(HomePizzaBoxAnchorKey.self) { anchor in
                GeometryReader { overlay in
                    if showsPizzas, let anchor {
                        let box = overlay[anchor]
                        let horizontal = usesHorizontalPizzas(availableWidth: contentWidth)
                        ZStack(alignment: .topLeading) {
                            pizzaBoxCloseTarget(box: box, availableSize: overlay.size, opensSideways: horizontal)
                            if !(dynamicTypeSize.isAccessibilitySize && viewModel.completedRooms.isEmpty) {
                                HomePizzaBoxContents(rooms: viewModel.completedRooms, isGuest: currentUser == nil,
                                                     usesHorizontalLayout: horizontal, anchor: box,
                                                     availableSize: overlay.size, coverAssetName: coverAssetNameForRoom) { roomID in
                                    guard viewModel.completedRooms.contains(where: { $0.id == roomID }) else { return }
                                    showsPizzas = false
                                    onOpenRoom(roomID)
                                }
                            }
                        }
                        .frame(width: overlay.size.width, height: overlay.size.height, alignment: .topLeading)
                    }
                }
            }
            .accessibilityAction(.escape) { showsPizzas = false }
            .environment(\.appWindowLayout, layout)
        }
        .phoneTabHeader("홈", accessibilityTitle: voiceOver("home.title.phone", "RETO, 홈"),
                        backgroundColor: selectedCharacter?.homeBackgroundColor ?? .surfaceCanvas) {
            NotificationBellButton()
        }
        .background((selectedCharacter?.homeBackgroundColor ?? Color.surfaceCanvas).ignoresSafeArea())
        .minimalNavigationBackButtonTitle()
        .onDisappear { showsPizzas = false }
        .onChange(of: isActive) { _, active in
            if !active { showsPizzas = false }
        }
    }

    /// 피자 목록 뒤에 두어 피자 선택·스크롤을 유지하면서 상자 주변에서도 닫을 수 있게 한다.
    @ViewBuilder
    private func pizzaBoxCloseTarget(box: CGRect, availableSize: CGSize, opensSideways: Bool) -> some View {
        let expanded = CGRect(x: box.minX - 32, y: box.minY - 44,
                              width: box.width + 64 + (opensSideways ? box.width : 0), height: box.height + 52)
        let target = expanded.intersection(CGRect(origin: .zero, size: availableSize))
        if !target.isNull && !target.isEmpty {
            Button {
                withAnimation(reduceMotion ? nil : .spring(response: 0.65, dampingFraction: 0.9)) {
                    showsPizzas = false
                }
            } label: {
                Color.clear
                    .frame(width: target.width, height: target.height)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .position(x: target.midX, y: target.midY)
            // VoiceOver는 기존 상자 버튼과 닫기 동작을 사용하므로 중복 요소를 만들지 않는다.
            .accessibilityHidden(true)
        }
    }

    private func characterStage(coversOnly: Bool) -> some View {
        HomeCharacterStage(selection: Binding(get: { selectedCharacter }, set: selectCharacter),
                           isActive: isActive, usesCompactLayout: coversOnly)
            .simultaneousGesture(characterSwipe)
    }

    private func recommendations(for character: RoomCardCharacter, availableWidth: CGFloat, coversOnly: Bool) -> some View {
        HomeRecommendationsView(character: character, availableWidth: availableWidth, coversOnly: coversOnly,
                                userID: currentUser?.id, services: services,
                                coverAssetName: coverAssetNameForBook,
                                characterTransition: characterTransition)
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
        let nickname = currentUser?.nickname.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !nickname.isEmpty else {
            return "토핑들이 추천해주는 한 조각을 확인해 보세요."
        }
        return "\(nickname)님을 위해 토핑들이 추천해주는 한 조각을 확인해 보세요."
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
                    .foregroundStyle(character?.homeAccentColor ?? Color.textPrimary)
                    .accessibilityAddTraits(.isHeader)
            }
            Text(character?.homeContent.subtitle ?? introductionMessage)
                .id(character)
                .transition(.opacity)
                .font(Font.Pretendard.body)
                .foregroundStyle(character == nil ? Color.textTertiary : Color.textPrimary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func usesHorizontalPizzas(availableWidth: CGFloat) -> Bool {
        AppLayout.isPhone || availableWidth < 650
    }

    private func footer(availableWidth: CGFloat, matchesBoxHeight: Bool) -> some View {
        let isCompact = AppLayout.isPhone || availableWidth < 650 || dynamicTypeSize.isAccessibilitySize
        return HomeFooterLayout(compact: isCompact, matchesBoxHeight: matchesBoxHeight) {
            HomePizzaBoxView(isExpanded: $showsPizzas, hasPizzas: !viewModel.completedRooms.isEmpty,
                             pizzaCount: viewModel.completedRooms.count,
                             opensSideways: usesHorizontalPizzas(availableWidth: availableWidth))
            .disabled(!viewModel.loadState.hasLoadedContent)

            if !viewModel.loadState.hasLoadedContent {
                ListLoadPlaceholder(phase: viewModel.loadState.phase, onRetry: onRetryLoading)
                    .frame(maxWidth: .infinity)
            } else {
                HomeExchangeBar(
                    room: viewModel.selectedRoom, rooms: viewModel.readingRooms,
                    availableWidth: max(0, availableWidth - (isCompact ? 0 : 135)),
                    isGuest: currentUser == nil,
                    coverAssetName: viewModel.selectedRoom.flatMap { coverAssetNameForRoom($0.id) },
                    onSelectRoom: { viewModel.selectRoom(id: $0) },
                    onReadBook: onReadBook, onOpenRoom: onOpenRoom,
                    onCreateRoom: onCreateRoom, onJoinWithCode: onJoinWithCode
                )
            }
        }
    }
}

/// 가로 iPad에서는 교환독서 카드를 먼저 측정해 상자의 닫힌 높이를 똑같이 맞춘다.
private struct HomeFooterLayout: Layout {
    let compact: Bool
    let matchesBoxHeight: Bool

    private func sizes(width: CGFloat, subviews: Subviews) -> (box: CGSize, card: CGSize) {
        guard subviews.count == 2 else { return (.zero, .zero) }
        if compact {
            return (CGSize(width: 56, height: 56 * 256 / 246),
                    subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil)))
        }
        var boxWidth: CGFloat = 115
        var card = CGSize.zero
        for _ in 0..<8 {
            card = subviews[1].sizeThatFits(ProposedViewSize(width: max(0, width - boxWidth - 20), height: nil))
            let nextWidth = matchesBoxHeight ? card.height * 246 / 256 : 115
            if abs(nextWidth - boxWidth) < 0.5 { boxWidth = nextWidth; break }
            boxWidth = nextWidth
        }
        return (CGSize(width: boxWidth, height: boxWidth * 256 / 246), card)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let measured = sizes(width: width, subviews: subviews)
        return CGSize(width: width, height: compact ? measured.box.height + 12 + measured.card.height
                      : max(measured.box.height, measured.card.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let measured = sizes(width: bounds.width, subviews: subviews)
        subviews[0].place(at: CGPoint(x: bounds.minX, y: compact ? bounds.minY : bounds.maxY - measured.box.height),
                          anchor: .topLeading, proposal: ProposedViewSize(measured.box))
        subviews[1].place(at: CGPoint(x: compact ? bounds.minX : bounds.minX + measured.box.width + 20,
                                    y: compact ? bounds.minY + measured.box.height + 12 : bounds.maxY - measured.card.height),
                          anchor: .topLeading, proposal: ProposedViewSize(measured.card))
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
