//
//  HomeView.swift
//  BookPizza
//
//  Created by kosoobin on 10/6/26.
//

import SwiftUI

/// 홈 탭. 다른 담당 화면으로의 이동은 호출하는 쪽에서 연결한다.
struct HomeView: View {
    @State private var viewModel: HomeViewModel
    @State private var isNotificationReadMenuPresented = false
    private let coverAssetNameForRoom: (String) -> String?
    private let onReadBook: (String) -> Void
    private let onOpenRoom: (String) -> Void
    private let onCreateRoom: () -> Void
    private let onJoinWithCode: () -> Void
    private let onOpenNotification: (HomeNotificationDisplayData) -> Void

    // 화면 이동이 필요한 호출부에서는 HomeNavigationView를 사용한다.
    init(
        viewModel: HomeViewModel,
        coverAssetNameForRoom: @escaping (String) -> String? = { _ in nil },
        onReadBook: @escaping (String) -> Void = { _ in },
        onOpenRoom: @escaping (String) -> Void = { _ in },
        onCreateRoom: @escaping () -> Void = {},
        onJoinWithCode: @escaping () -> Void = {},
        onOpenNotification: @escaping (HomeNotificationDisplayData) -> Void = { _ in }
    ) {
        _viewModel = State(initialValue: viewModel)
        self.coverAssetNameForRoom = coverAssetNameForRoom
        self.onReadBook = onReadBook
        self.onOpenRoom = onOpenRoom
        self.onCreateRoom = onCreateRoom
        self.onJoinWithCode = onJoinWithCode
        self.onOpenNotification = onOpenNotification
    }

    /// Service 연결 전 앱에서는 목업 방을 노출하지 않고 빈 상태로 시작한다.
    init() {
        self.init(viewModel: HomeViewModel())
    }

    var body: some View {
        GeometryReader { geometry in
            let contentWidth = max(0, geometry.size.width - TabScreenLayout.horizontalPadding * 2)

            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    TabScreenTitle("홈")

                    if let room = viewModel.selectedRoom {
                        HomeReadingRoomCard(
                            data: room,
                            rooms: viewModel.rooms,
                            availableWidth: contentWidth,
                            coverAssetName: coverAssetNameForRoom(room.id),
                            onSelectRoom: { viewModel.selectRoom(id: $0) },
                            onReadBook: onReadBook,
                            onOpenRoom: onOpenRoom
                        )
                        readingSupplementarySections(availableWidth: contentWidth)
                    } else {
                        HomeEmptyStateView(
                            availableWidth: contentWidth,
                            notifications: viewModel.notifications,
                            isReadMenuPresented: $isNotificationReadMenuPresented,
                            onMarkAllAsRead: viewModel.markAllNotificationsAsRead,
                            onOpenNotification: onOpenNotification,
                            onCreateRoom: onCreateRoom,
                            onJoinWithCode: onJoinWithCode
                        )
                    }
                }
                .tabScreenPadding()
                // 자식의 최소 너비가 아니라 현재 창을 기준으로 전체 스크롤 콘텐츠의 폭을 정한다.
                .frame(width: geometry.size.width, alignment: .topLeading)
            }
        }
        .analyticsScreen(.home)
        .background(Color.surfaceCanvas.ignoresSafeArea())
        .navigationTitle("홈")
        .toolbar(.hidden, for: .navigationBar)
        .minimalNavigationBackButtonTitle()
        .onTapGesture { isNotificationReadMenuPresented = false }
        .onDisappear { isNotificationReadMenuPresented = false }
    }

    private func readingSupplementarySections(availableWidth: CGFloat) -> some View {
        let showsColumns = availableWidth >= 650
        // 자식 뷰는 그대로 두고, 창에 두 카드가 들어가는지에 따라 쌓는 방향만 바꾼다.
        let layout = showsColumns
            ? AnyLayout(HStackLayout(alignment: .top, spacing: 32))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 32))

        return layout {
            HomeSectionCard(title: "함께 구운 피자", iconName: "pizza") {
                HomeCompletedPizzasView(rooms: viewModel.completedRooms)
            }
            .frame(maxWidth: showsColumns ? 330 : .infinity)

            HomeNotificationsView(
                notifications: viewModel.notifications,
                contentHeight: 413,
                isReadMenuPresented: $isNotificationReadMenuPresented,
                onMarkAllAsRead: viewModel.markAllNotificationsAsRead,
                onOpenNotification: onOpenNotification
            )
        }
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
                notificationService: { nil },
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
