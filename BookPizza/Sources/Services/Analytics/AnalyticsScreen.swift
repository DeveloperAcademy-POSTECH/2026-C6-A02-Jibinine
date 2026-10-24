//
//  AnalyticsScreen.swift
//  BookPizza
//
//  Created by kosoobin on 10/25/26.
//

import Clarity
import SwiftUI

/// UT 녹화 · 열 지도에서 화면을 구분하는 이름
/// - SwiftUI 앱은 UIKit 입장에서 화면이 하나(UIHostingController)뿐이라, 이름을 직접 붙여야 화면별로 나뉜다
/// - 사용: 화면 body에 `.analyticsScreen(.home)`
enum AnalyticsScreen: String {
    // 로그인 · 회원가입
    case login = "Login"
    case signUp = "SignUp"
    case emailVerification = "EmailVerification"
    case profileSetup = "ProfileSetup"
    case passwordReset = "PasswordReset"

    // 메인 탭
    case home = "Home"
    case roomList = "RoomList"
    case bookcase = "Bookcase"
    case myPage = "MyPage"

    // 교환독서 방
    case roomDetail = "RoomDetail"
    case roomSettings = "RoomSettings"
    case discussionList = "DiscussionList"
    case reading = "Reading"

    // 방 만들기 · 참여
    case roomCreation = "RoomCreation"
    case toppingSelection = "ToppingSelection"
    case invitationCode = "InvitationCode"

    // 책 · 리뷰
    case bookDetail = "BookDetail"
    case reviewList = "ReviewList"
    case bookReview = "BookReview"

    // 마이페이지 하위
    case settings = "Settings"
    case wishlist = "Wishlist"
    case myReviews = "MyReviews"
    case accountDeletion = "AccountDeletion"
}

extension AnalyticsTracker {
    /// 지금 보이는 화면들 (나중에 나타난 화면이 맨 뒤)
    /// - 전체 화면 모달을 닫거나 뒤로 갔을 때, 아래 화면의 이름으로 자동으로 되돌리기 위해 쌓아 둔다
    private static var visibleScreens: [AnalyticsScreen] = []
    /// Clarity에 마지막으로 알린 화면 (같은 이름을 반복해서 보내지 않기 위해)
    private static var reportedScreen: AnalyticsScreen?

    static func screenAppeared(_ screen: AnalyticsScreen) {
        visibleScreens.removeAll { $0 == screen }
        visibleScreens.append(screen)
        reportCurrentScreen()
    }

    static func screenDisappeared(_ screen: AnalyticsScreen) {
        visibleScreens.removeAll { $0 == screen }
        reportCurrentScreen()
    }

    /// 맨 위 화면이 바뀌었을 때만 Clarity에 알림 (이름이 바뀌면 Clarity가 새 "화면 방문"으로 기록)
    private static func reportCurrentScreen() {
        guard isEnabled, let screen = visibleScreens.last, screen != reportedScreen else { return }
        reportedScreen = screen
        _ = ClaritySDK.setCurrentScreenName(screen.rawValue)
    }
}

extension View {
    /// 이 화면이 보이는 동안 UT 녹화의 화면 이름을 지정
    func analyticsScreen(_ screen: AnalyticsScreen) -> some View {
        onAppear { AnalyticsTracker.screenAppeared(screen) }
            .onDisappear { AnalyticsTracker.screenDisappeared(screen) }
    }
}
