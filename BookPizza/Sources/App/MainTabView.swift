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
    @State private var bookcasePath = NavigationPath()
    @State private var myPagePath = NavigationPath()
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
                NavigationStack(path: $bookcasePath) {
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
                        GuestMyPageView()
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
            requestedRoomID = roomID
            selectedTab = .exchange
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
