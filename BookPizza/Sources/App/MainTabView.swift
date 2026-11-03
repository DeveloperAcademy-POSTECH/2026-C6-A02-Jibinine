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
    /// 교환독서 탭 밖에서 열기를 요청한 방
    @State private var requestedRoomID: Room.ID?
    /// Guest 화면에서 요청한 로그인 시작 화면의 표시 여부
    @State private var showsAuthentication = false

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
                    NavigationStack {
                        GuestHomeView(bookService: session.services.book)
                    }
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
                    NavigationStack {
                        GuestRoomView()
                    }
                }
            } label: {
                tabLabel(.exchange)
            }

            Tab(value: AppTab.bookcase) {
                // iPadOS 18의 TabView 안에서 외부 path를 바인딩하면 한 번의 탭이 두 번 push될 수 있다.
                // 이 탭은 프로그래밍 방식 경로 제어가 필요하지 않아 시스템이 경로를 관리하게 둔다.
                NavigationStack {
                    if let currentUser = session.currentUser {
                        BookcaseView(
                            userID: currentUser.id,
                            services: session.services,
                            isActive: selectedTab == .bookcase
                        )
                    } else {
                        BookcaseView(
                            services: session.services,
                            isActive: selectedTab == .bookcase
                        )
                    }
                }
            } label: {
                tabLabel(.bookcase)
            }

            Tab(value: AppTab.myPage) {
                if let currentUser = session.currentUser {
                    MyPageView(
                        viewModel: MyPageViewModel(
                            userId: currentUser.id,
                            services: session.services
                        ),
                        isActive: selectedTab == .myPage
                    )
                } else {
                    NavigationStack {
                        GuestMyPageView()
                    }
                }
            } label: {
                tabLabel(.myPage)
            }
        }
        .onAppear {
            PerformanceSignpost.loadingEvent("MainTabAppeared", detail: "selected=\(selectedTab.title)")
        }
        .onChange(of: selectedTab) { _, tab in
            PerformanceSignpost.loadingEvent("TabSelected", detail: "selected=\(tab.title)")
        }
        // 하위 화면에서 @Environment(\.selectTab)으로 탭을 바꿀 수 있게 내려줌
        .environment(\.selectTab, SelectTabAction { tab in
            selectedTab = tab
        })
        .environment(\.openRoom, OpenRoomAction { roomID in
            openRoom(roomID)
        })
        .environment(\.requestAuthentication, RequestAuthenticationAction {
            showsAuthentication = true
        })
        .fullScreenCover(isPresented: $showsAuthentication) {
            NavigationStack {
                LoginView(
                    viewModel: LoginViewModel(authService: session.services.auth)
                )
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button {
                            showsAuthentication = false
                        } label: {
                            Image(systemName: "xmark")
                        }
                        .accessibilityLabel("로그인 닫기")
                    }
                }
            }
        }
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
