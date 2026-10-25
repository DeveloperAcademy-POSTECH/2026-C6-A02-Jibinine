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
    @State private var selectedTab: AppTab = .home
    @State private var homeNavigationDepth = 0
    @State private var exchangeNavigationDepth = 0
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
                        services: session.services,
                        onNavigationDepthChanged: { homeNavigationDepth = $0 }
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
                        requestedRoomID: $requestedRoomID,
                        onNavigationDepthChanged: { exchangeNavigationDepth = $0 }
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
            } label: {
                tabLabel(.myPage)
            }
        }
        // 탭바 visibility는 각 하위 화면이 아니라 메인 탭에서 한 번만 결정한다.
        // 선택한 탭의 루트에서는 표시하고, NavigationStack의 하위 화면에서는 숨긴다.
        .toolbar(activeNavigationDepth == 0 ? .visible : .hidden, for: .tabBar)
        // 하위 화면에서 @Environment(\.selectTab)으로 탭을 바꿀 수 있게 내려줌
        .environment(\.selectTab, SelectTabAction { tab in
            selectedTab = tab
        })
        .environment(\.openRoom, OpenRoomAction { roomID in
            // 다른 탭에서 방 상세를 요청하면 실제 path가 갱신되기 전부터 탭바를 숨겨
            // 탭 전환과 상세 진입 사이에 탭바가 잠깐 나타나는 것을 막는다.
            exchangeNavigationDepth = 1
            requestedRoomID = roomID
            selectedTab = .exchange
        })
    }

    private var activeNavigationDepth: Int {
        switch selectedTab {
        case .home:
            homeNavigationDepth
        case .exchange:
            exchangeNavigationDepth
        case .bookcase:
            bookcasePath.count
        case .myPage:
            myPagePath.count
        }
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
