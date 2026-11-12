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
    @Environment(\.isDuoFolded) private var isDuoFolded
    @State private var viewModel: HomeViewModel
    @State private var isNotificationMenuPresented = false
    private let coverAssetNameForRoom: (String) -> String?
    private let onReadBook: (String) -> Void
    private let onOpenRoom: (String) -> Void
    private let onCreateRoom: () -> Void
    private let onJoinWithCode: () -> Void
    private let onOpenNotification: (HomeNotificationDisplayData) -> Void
    /// 당겨서 새로고침. 다른 참여자의 진도·방 이름처럼 알림 없이 바뀌는 정보를 직접 갱신한다
    private let onRefresh: () async -> Void
    private let onRetryLoading: () -> Void

    // 화면 이동이 필요한 호출부에서는 HomeNavigationView를 사용한다.
    init(
        viewModel: HomeViewModel,
        coverAssetNameForRoom: @escaping (String) -> String? = { _ in nil },
        onReadBook: @escaping (String) -> Void = { _ in },
        onOpenRoom: @escaping (String) -> Void = { _ in },
        onCreateRoom: @escaping () -> Void = {},
        onJoinWithCode: @escaping () -> Void = {},
        onRefresh: @escaping () async -> Void = {},
        onRetryLoading: @escaping () -> Void = {},
        onOpenNotification: @escaping (HomeNotificationDisplayData) -> Void = { _ in }
    ) {
        _viewModel = State(initialValue: viewModel)
        self.coverAssetNameForRoom = coverAssetNameForRoom
        self.onReadBook = onReadBook
        self.onOpenRoom = onOpenRoom
        self.onCreateRoom = onCreateRoom
        self.onJoinWithCode = onJoinWithCode
        self.onOpenNotification = onOpenNotification
        self.onRefresh = onRefresh
        self.onRetryLoading = onRetryLoading
    }

    /// Service 연결 전 앱에서는 목업 방을 노출하지 않고 빈 상태로 시작한다.
    init() {
        self.init(viewModel: HomeViewModel(roomsByRecentReading: []))
    }

    var body: some View {
        AppLayoutReader { layout in
            let contentWidth = max(0, layout.width - layout.horizontalPadding * 2)

            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    // VoiceOver 제목은 + 버튼 순서를 정하는 roomAddFloatingButton(HomeNavigationView)이 같은 자리에 대신 둔다
                    TabScreenTitle("홈", anchorsAccessibilityTitle: true, accessibilityTitle: voiceOver("tab.home", "홈"))

                    if !viewModel.loadState.hasLoadedContent {
                        ListLoadPlaceholder(phase: viewModel.loadState.phase, onRetry: onRetryLoading)
                    } else if let room = viewModel.selectedRoom {
                        HomeReadingRoomCard(
                            data: room,
                            rooms: viewModel.readingRooms,
                            availableWidth: contentWidth,
                            coverAssetName: coverAssetNameForRoom(room.id),
                            onSelectRoom: { viewModel.selectRoom(id: $0) },
                            onReadBook: onReadBook,
                            onOpenRoom: onOpenRoom
                        )
                        readingSupplementarySections(availableWidth: contentWidth, usesCompactLayout: layout.isCompact)
                    } else if !viewModel.completedRooms.isEmpty {
                        HomeReadingEmptyCard(
                            availableWidth: contentWidth,
                            onCreateRoom: onCreateRoom,
                            onJoinWithCode: onJoinWithCode
                        )
                        readingSupplementarySections(availableWidth: contentWidth, usesCompactLayout: layout.isCompact)
                    } else {
                        HomeEmptyStateView(
                            availableWidth: contentWidth,
                            notifications: viewModel.notifications,
                            isNotificationMenuPresented: $isNotificationMenuPresented,
                            onMarkAllAsRead: viewModel.markAllNotificationsAsRead,
                            onClearAll: viewModel.clearAllNotifications,
                            onOpenNotification: onOpenNotification,
                            onCreateRoom: onCreateRoom,
                            onJoinWithCode: onJoinWithCode
                        )
                    }
                }
                .tabScreenPadding()
                // 자식의 최소 너비가 아니라 현재 창을 기준으로 전체 스크롤 콘텐츠의 폭을 정한다.
                .frame(width: layout.width, alignment: .topLeading)
            }
            .refreshable {
                // 새로고침 중 화면이 다시 그려지면 SwiftUI가 이 작업을 취소해 로딩이 중간에 끊긴다.
                // 별도 Task는 취소를 이어받지 않으므로 끝까지 불러오고, 그동안 스피너도 유지된다.
                await Task { await onRefresh() }.value
            }
        }
        .phoneTabHeader("홈", anchorsAccessibilityTitle: true, accessibilityTitle: voiceOver("home.title.phone", "RETO, 홈"))
        .background(Color.surfaceCanvas.ignoresSafeArea())
        .navigationTitle("홈")
        // 내비게이션 바를 숨기면 iPad 플로팅 탭 바가 놓일 자리가 없어 콘텐츠 위에 겹친다.
        // 투명한 바를 남겨 두면 탭 바가 그 줄에 들어가고, 당겨서 새로고침 스피너도 바 아래에 보인다.
        // 제목은 화면의 큰 제목(TabScreenTitle)만 보여주고 바의 제목은 지운다.
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
        .toolbar(AppLayout.isPhone ? .hidden : .visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .minimalNavigationBackButtonTitle()
        .onTapGesture { isNotificationMenuPresented = false }
        .onDisappear { isNotificationMenuPresented = false }
    }

    private func readingSupplementarySections(availableWidth: CGFloat, usesCompactLayout: Bool) -> some View {
        let showsColumns = availableWidth >= 650 || (isDuoDevice && !isDuoFolded && availableWidth >= 500)
        let pizzaColumnWidth = isDuoDevice ? min(330, (availableWidth - 32) / 2) : 330
        // 자식 뷰는 그대로 두고, 창에 두 카드가 들어가는지에 따라 쌓는 방향만 바꾼다.
        let layout = showsColumns
            ? AnyLayout(HStackLayout(alignment: .top, spacing: 32))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 32))

        return layout {
            if AppLayout.isPhone || usesCompactLayout { notificationsSection }
            HomeSectionCard(
                title: "함께 구운 피자",
                accessibilityTitle: voiceOver("home.section.pizzas", "함께 구운 피자"),
                iconName: "pizza"
            ) {
                HomeCompletedPizzasView(
                    rooms: viewModel.completedRooms,
                    onOpenRoom: onOpenRoom
                )
            }
            .frame(maxWidth: showsColumns ? pizzaColumnWidth : .infinity)

            if !AppLayout.isPhone && !usesCompactLayout { notificationsSection }
        }
    }

    private var notificationsSection: some View {
        HomeNotificationsView(
            notifications: viewModel.notifications,
            contentHeight: 413,
            isMenuPresented: $isNotificationMenuPresented,
            onMarkAllAsRead: viewModel.markAllNotificationsAsRead,
            onClearAll: viewModel.clearAllNotifications,
            onOpenNotification: onOpenNotification
        )
    }

}

private struct HomePreview: View {
    @State private var viewModel = HomeViewModel(
        roomsByRecentReading: HomePreviewData.allRooms,
        notifications: HomePreviewData.notifications
    )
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
                Button("알림 없음") {
                    resetPreview(cards: HomePreviewData.allRooms, showsNotifications: false)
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
        .preferredColorScheme(.light)
    }

    private func resetPreview(cards: [RoomCardDisplayData], showsNotifications: Bool = true) {
        viewModel.updateRooms(roomsByRecentReading: cards)
        viewModel.updateNotifications(showsNotifications ? HomePreviewData.notifications(in: cards) : [])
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
