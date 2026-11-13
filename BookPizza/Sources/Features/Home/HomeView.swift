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
    @Environment(\.isDuoDevice) private var isDuoDevice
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
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 24) {
                        introduction

                        if let selectedCharacter {
                            HomeRecommendationsView(character: selectedCharacter, availableWidth: contentWidth,
                                                    userID: currentUser?.id, services: services,
                                                    coverAssetName: coverAssetNameForBook,
                                                    characterTransition: characterTransition)
                                .padding(.top, 24)
                                .transition(.opacity)
                        }

                        Spacer(minLength: 0)
                        HomeCharacterStage(selection: Binding(get: { selectedCharacter }, set: selectCharacter), isActive: isActive)
                            .frame(height: selectedCharacter == nil ? min(400, max(240, layout.width * 0.33)) :
                                    max(210, min(280, layout.width * 0.22)))
                            .padding(.horizontal, -layout.horizontalPadding)
                    }
                    .contentShape(Rectangle())
                    .simultaneousGesture(characterSwipe)
                    .accessibilityAction(named: "다음 캐릭터") { moveCharacter(by: 1) }
                    .accessibilityAction(named: "이전 캐릭터") { moveCharacter(by: -1) }

                    footer(availableWidth: contentWidth)
                }
                .padding(.horizontal, layout.horizontalPadding)
                .padding(.vertical, 16)
                .frame(width: layout.width)
                .frame(minHeight: geometry.size.height, alignment: .topLeading)
            }
            .environment(\.appWindowLayout, layout)
            .refreshable { await Task { await onRefresh() }.value }
        }
        .background((selectedCharacter?.homeBackgroundColor ?? Color.surfaceCanvas).ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            logoToolbar
            // iPad·Duo는 HomeNavigationView의 공용 오버레이를 사용한다.
            if AppLayout.isPhone && !isDuoDevice {
                ToolbarItem(placement: .topBarTrailing) {
                    NotificationBellButton()
                }
            }
        }
        .minimalNavigationBackButtonTitle()
        .onDisappear { showsPizzas = false }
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

    @ToolbarContentBuilder
    private var logoToolbar: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .topBarLeading) { logo }
                .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .topBarLeading) { logo }
        }
    }

    private var logo: some View {
        Image("reto-illust-logo").resizable().scaledToFit()
            .frame(width: 40, height: 40)
            .accessibilityLabel(voiceOver("home.title.phone", "RETO, 홈"))
            .accessibilityAddTraits(.isHeader)
    }

    /// 게스트와 닉네임이 비어 있는 프로필에는 이름을 붙이지 않는다.
    private var introductionMessage: String {
        let nickname = currentUser?.nickname.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !nickname.isEmpty else {
            return "토핑들이 추천해주는 한 조각을 확인해 보세요."
        }
        return "\(nickname)님을 위해 토핑들이 추천해주는 한 조각을 확인해 보세요."
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if let selectedCharacter {
                    Image(selectedCharacter.assetName).resizable().scaledToFit()
                        .frame(width: 30, height: 30).accessibilityHidden(true)
                }
                Text(selectedCharacter?.homeContent.title ?? "오늘은 어떤 이야기를 맛볼까요?")
                    .id(selectedCharacter)
                    .transition(.opacity)
                    .font(Font.Pretendard.display).tracking(-0.56)
                    .foregroundStyle(selectedCharacter?.homeAccentColor ?? Color.textPrimary)
                    .accessibilityAddTraits(.isHeader)
            }
            Text(selectedCharacter?.homeContent.subtitle ?? introductionMessage)
                .id(selectedCharacter)
                .transition(.opacity)
                .font(Font.Pretendard.body)
                .foregroundStyle(selectedCharacter == nil ? Color.textTertiary : Color.textPrimary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func footer(availableWidth: CGFloat) -> some View {
        let isCompact = availableWidth < 650 || dynamicTypeSize.isAccessibilitySize
        let layout = isCompact
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .bottom, spacing: 20))
        return layout {
            // 5단계에서 박스 열림과 펼쳐지는 목록으로 교체한다. 기존 피자 조회는 계속 제공한다.
            Button { showsPizzas = true } label: {
                Image("pizza-box-top").resizable().scaledToFit()
                    .frame(width: isCompact ? 56 : 115, height: isCompact ? 60 : 120)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(voiceOver("home.section.pizzas", "함께 구운 피자"))
            .frame(minWidth: 44, minHeight: 44)
            .popover(isPresented: $showsPizzas) {
                ScrollView {
                    HomeCompletedPizzasView(rooms: viewModel.completedRooms) { roomID in
                        showsPizzas = false
                        onOpenRoom(roomID)
                    }
                    .padding(24)
                }
                .frame(idealWidth: 360, idealHeight: 440)
                .presentationDetents([.medium, .large])
            }

            if !viewModel.loadState.hasLoadedContent {
                ListLoadPlaceholder(phase: viewModel.loadState.phase, onRetry: onRetryLoading)
                    .frame(maxWidth: .infinity)
            } else {
                HomeExchangeBar(
                    room: viewModel.selectedRoom, rooms: viewModel.readingRooms,
                    availableWidth: max(0, availableWidth - (isCompact ? 0 : 135)),
                    coverAssetName: viewModel.selectedRoom.flatMap { coverAssetNameForRoom($0.id) },
                    onSelectRoom: { viewModel.selectRoom(id: $0) },
                    onReadBook: onReadBook, onOpenRoom: onOpenRoom,
                    onCreateRoom: onCreateRoom, onJoinWithCode: onJoinWithCode
                )
            }
        }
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
