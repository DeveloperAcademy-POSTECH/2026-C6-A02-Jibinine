//
//  RootView.swift
//  BookPizza
//
//  Created by kosoobin on 10/12/26.
//

import SwiftUI

/// 앱의 첫 화면. 로그인 상태(SessionStore.state)에 따라 보여줄 화면을 바꾼다.
struct RootView: View {
    @Environment(SessionStore.self) private var session

    var body: some View {
        Group {
            switch session.state {
            case .loading:
                ProgressView()
            case .signedOut:
                // 로그인 전에도 공개 콘텐츠를 둘러볼 수 있도록 메인 탭으로 진입한다.
                // 로그인 화면은 각 Guest 화면의 로그인 유도 동작에서 별도로 연다.
                MainTabView()
            case .needsEmailVerification:
                NavigationStack {
                    EmailVerificationView(
                        viewModel: EmailVerificationViewModel(authService: session.services.auth)
                    )
                }
            case .needsProfile(let authUser):
                NavigationStack {
                    ProfileSetupView(
                        viewModel: ProfileSetupViewModel(userId: authUser.uid, userService: session.services.user)
                    )
                }
            case .signedIn(let user):
                // 계정(uid)이 바뀌면 메인 탭 전체를 새로 만든다
                // → 이전 계정의 화면 상태(@State로 유지되는 ViewModel 등)가 다음 계정에 남지 않게
                MainTabView()
                    .id(user.id)
            case .failed(let message):
                ContentUnavailableView {
                    Label(message, systemImage: "wifi.exclamationmark")
                } actions: {
                    Button("다시 시도") {
                        Task { await session.refresh() }
                    }
                }
            }
        }
        .animation(.default, value: session.state)
        .task {
            await PerformanceSignpost.$loadingContext.withValue("launch request=\(UUID().uuidString)") {
                await session.start()
            }
        }
    }
}

#Preview("로그인 상태") {
    let session = SessionStore(services: .mock)
    RootView()
        .environment(session)
        .environment(\.services, session.services)
}

#Preview("로그아웃 상태") {
    let session = SessionStore(services: .makeMock(isSignedIn: false))
    RootView()
        .environment(session)
        .environment(\.services, session.services)
}
