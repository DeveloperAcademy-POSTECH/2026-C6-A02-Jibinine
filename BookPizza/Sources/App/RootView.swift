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
    @Environment(\.voiceOverLocalization) private var voiceOver
    /// 음성 도움말 진행자. 앱에 하나만 두고 환경값으로 내려준다
    /// → 첫 화면 안내와 읽는 화면 안내가 동시에 말하지 않게 (새로 시작하면 이전 흐름은 멈춤)
    @State private var voiceHelp = VoiceHelpCoordinator()
    @State private var launch = HomeLaunchState()

    private var opensHome: Bool {
        switch session.state {
        case .signedOut, .signedIn: true
        default: false
        }
    }

    var body: some View {
        Group {
            switch session.state {
            case .loading:
                Color.surfaceCanvas
                    .ignoresSafeArea()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(voiceOver("auth.session.loading", "로그인 상태 확인 중"))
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
            case .failed:
                ContentUnavailableView {
                    Label("사용자 정보를 불러오지 못했어요.", systemImage: "wifi.exclamationmark")
                        .accessibilityLabel(voiceOver("auth.session.profileLoadFailed", "사용자 정보를 불러오지 못했어요."))
                } actions: {
                    Button("다시 시도") {
                        Task { await session.refresh() }
                    }
                    .accessibilityLabel(voiceOver("room.list.loading.retry", "다시 시도"))
                }
            }
        }
        // 로그인 확인 중의 작은 ProgressView 크기가 스플래시의 좌표계가 되지 않게 한다.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(launch.isPresenting ? nil : .default, value: session.state)
        .environment(launch)
        .allowsHitTesting(!launch.isPresenting)
        .accessibilityHidden(launch.isPresenting)
        .overlayPreferenceValue(HomeLaunchTargetsKey.self) { targets in
            if launch.isPresenting {
                HomeLaunchSplash(launch: launch, isReady: session.state != .loading,
                                 opensHome: opensHome, targets: targets)
            }
        }
        .reduceMotionAnimation(.default, value: session.state)
        // 앱 첫 화면 음성 도움말: 로그인 상태 확인(로딩)이 끝나 첫 화면이 보인 뒤에 시작
        .voiceHelp(.welcome, isEnabled: session.state != .loading && !launch.isPresenting)
        // 환경값은 "안쪽"에만 전달된다 → voiceHelp modifier가 진행자를 읽을 수 있게 그 바깥에서 넣는다
        .environment(voiceHelp)
        .task {
            #if DEBUG
            // 테스트용: Scheme > Run > Arguments에 -resetVoiceHelp를 넣고 실행하면 처음 사용자처럼 다시 안내받는다
            if ProcessInfo.processInfo.arguments.contains("-resetVoiceHelp") {
                VoiceHelpProgressStore().reset()
            }
            #endif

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
