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
                    // TODO: Step 2에서 방 목록 조회·상세 연결
                    RoomNavigationView(
                        listViewModel: RoomListViewModel(),
                        userId: currentUser.id,
                        services: session.services
                    )
                } else {
                    ProgressView()
                }
            } label: {
                tabLabel(.exchange)
            }

            Tab(value: AppTab.bookcase) {
                NavigationStack {
                    if let currentUser = session.currentUser {
                        BookcaseView(
                            userID: currentUser.id,
                            services: session.services
                        )
                    } else {
                        ProgressView()
                    }
                }
            } label: {
                tabLabel(.bookcase)
            }

            Tab(value: AppTab.myPage) {
                NavigationStack {
                    MyPageView(
                        viewModel: MyPageViewModel(
                            userId: session.currentUser?.id ?? "",
                            services: session.services
                        )
                    )
                }
            } label: {
                tabLabel(.myPage)
            }
        }
        // 하위 화면에서 @Environment(\.selectTab)으로 탭을 바꿀 수 있게 내려줌
        .environment(\.selectTab, SelectTabAction { tab in
            selectedTab = tab
        })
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
