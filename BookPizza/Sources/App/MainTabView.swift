//
//  MainTabView.swift
//  BookPizza
//
//  Created by kosoobin on 10/6/26.
//

import SwiftUI

/// 앱 메인 탭 화면. 탭마다 NavigationStack을 따로 둬서 탭을 오가도 각 탭의 화면 이동 상태가 유지된다.
struct MainTabView: View {
    @Environment(SessionStore.self) private var session
    @Environment(\.scenePhase) private var scenePhase
    @State private var roomJoinPushRouter = DiscussionPushService.shared.roomJoinRouter
    @State private var selectedTab: AppTab = .home
    @State private var bookcasePath = NavigationPath()
    @State private var myPagePath = NavigationPath()
    /// 교환독서 탭 밖에서 열기를 요청한 방
    @State private var requestedRoomID: Room.ID?

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab(value: AppTab.home) {
                if let currentUser = session.currentUser {
                    HomeNavigationView(
                        viewModel: HomeViewModel(),
                        userId: currentUser.id,
                        services: session.services
                    )
                } else {
                    ProgressView()
                }
            } label: {
                tabLabel(.home)
            }

            Tab(value: AppTab.exchange) {
                if let currentUser = session.currentUser {
                    RoomNavigationView(
                        listViewModel: RoomListViewModel(),
                        userId: currentUser.id,
                        services: session.services,
                        requestedRoomID: $requestedRoomID
                    )
                } else {
                    ProgressView()
                }
            } label: {
                tabLabel(.exchange)
            }

            Tab(value: AppTab.bookcase) {
                NavigationStack(path: $bookcasePath) {
                    if let currentUser = session.currentUser {
                        BookcaseView(
                            userID: currentUser.id,
                            services: session.services,
                            isActive: selectedTab == .bookcase
                        )
                    } else {
                        ProgressView()
                    }
                }
                .toolbar(bookcasePath.isEmpty ? .visible : .hidden, for: .tabBar)
            } label: {
                tabLabel(.bookcase)
            }

            Tab(value: AppTab.myPage) {
                NavigationStack(path: $myPagePath) {
                    if let currentUser = session.currentUser {
                        MyPageView(
                            viewModel: MyPageViewModel(
                                userId: currentUser.id,
                                services: session.services
                            ),
                            isActive: selectedTab == .myPage
                        )
                    } else {
                        ProgressView()
                    }
                }
                .toolbar(myPagePath.isEmpty ? .visible : .hidden, for: .tabBar)
            } label: {
                tabLabel(.myPage)
            }
        }
        // 하위 화면에서 @Environment(\.selectTab)으로 탭을 바꿀 수 있게 내려줌
        .environment(\.selectTab, SelectTabAction { tab in
            selectedTab = tab
        })
        .environment(\.openRoom, OpenRoomAction { roomID in
            openRoom(roomID)
        })
        // 로그인 완료 후 메인 탭이 생기거나, 작성·읽기 화면을 닫았을 때도 대기 요청을 처리한다.
        .task(id: scenePhase == .active && !roomJoinPushRouter.isDeferred ? roomJoinPushRouter.pendingRequest?.id : nil) {
            guard scenePhase == .active, !roomJoinPushRouter.isDeferred,
                  roomJoinPushRouter.pendingRequest != nil,
                  let userId = session.currentUser?.id else { return }
            if let roomID = await roomJoinPushRouter.openRoom(userId: userId, using: FirestoreHomeNotificationService()) {
                guard session.currentUser?.id == userId, !Task.isCancelled else { return }
                openRoom(roomID)
            }
        }
        .alert("알림", isPresented: Binding(
            get: { roomJoinPushRouter.errorMessage != nil },
            set: { if !$0 { roomJoinPushRouter.errorMessage = nil } }
        )) {
            Button("확인", role: .cancel) { roomJoinPushRouter.errorMessage = nil }
        } message: {
            Text(roomJoinPushRouter.errorMessage ?? "")
        }
    }

    private func openRoom(_ roomID: Room.ID) {
        requestedRoomID = roomID
        selectedTab = .exchange
    }

    /// 탭바에 들어가는 아이콘 (텍스트 없이 아이콘만, VoiceOver는 title로 읽음)
    private func tabLabel(_ tab: AppTab) -> some View {
        tab.icon(isSelected: selectedTab == tab)
            .accessibilityLabel(tab.title)
    }
}

#Preview {
    MainTabView()
        .environment(SessionStore(services: .mock))
}
