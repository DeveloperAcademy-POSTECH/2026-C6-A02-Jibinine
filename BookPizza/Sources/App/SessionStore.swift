//
//  SessionStore.swift
//  BookPizza
//
//  Created by kosoobin on 10/12/26.
//

import Foundation
import Observation

/// 앱의 로그인 상태. 이 값에 따라 RootView가 첫 화면을 고른다.
enum SessionState: Equatable {
    /// 앱 시작 직후, 로그인 상태 확인 중
    case loading
    /// 로그아웃 상태 → Guest용 메인 탭
    case signedOut
    /// 이메일 가입은 했지만 인증 메일 링크를 아직 안 누름 → 이메일 인증 화면
    case needsEmailVerification(AuthUser)
    /// 로그인은 됐지만 AppUser(닉네임, 독서 스타일)가 없음 → 프로필 설정 화면
    case needsProfile(AuthUser)
    /// 로그인 + 프로필 완료 → 메인 탭
    case signedIn(AppUser)
    /// 사용자 정보를 불러오지 못함 (네트워크 등)
    case failed(String)
}

/// 로그인 상태를 앱 전체에서 공유하는 저장소
/// - 로그인/회원가입/프로필 설정이 끝나면 각 화면에서 `refresh()`를 불러 상태를 다시 계산한다.
@Observable
final class SessionStore {
    private(set) var state: SessionState = .loading
    let services: AppServices

    init(services: AppServices) {
        self.services = services
    }

    /// 로그인한 사용자 프로필 (메인 탭 화면들에서 사용, 로그인 전이면 nil)
    var currentUser: AppUser? {
        if case .signedIn(let user) = state { return user }
        return nil
    }

    /// 앱 시작 시 한 번 호출. "로그인 유지"를 체크하지 않고 로그인했다면 로그아웃 후 상태를 확인한다.
    func start() async {
        if !Self.keepSignedIn, await services.auth.currentUser != nil {
            try? await services.auth.signOut()
        }
        await refresh()
    }

    /// 로그인 화면의 "로그인 유지" 체크 여부 (기기에 저장)
    /// - 저장된 값이 없으면 true로 취급 (프리뷰·기존 로그인 사용자는 로그인 유지)
    static var keepSignedIn: Bool {
        get { UserDefaults.standard.object(forKey: keepSignedInKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: keepSignedInKey) }
    }

    private static let keepSignedInKey = "keepSignedIn"

    /// 현재 계정 상태를 확인해서 state를 갱신한다.
    func refresh() async {
        guard let authUser = await services.auth.currentUser else {
            state = .signedOut
            return
        }
        // Apple 계정은 Apple이 이미 본인 확인을 했고, 이메일을 안 줄 수도 있어서 인증 단계를 건너뛴다.
        guard authUser.provider == .apple || authUser.isEmailVerified else {
            state = .needsEmailVerification(authUser)
            return
        }
        do {
            let user = try await services.user.fetchUser(id: authUser.uid)
            state = .signedIn(user)
        } catch ServiceError.notFound {
            state = .needsProfile(authUser)
        } catch {
            state = .failed("사용자 정보를 불러오지 못했어요.")
        }
    }

    /// 닉네임 등 프로필 수정 후: 로그인 상태는 그대로 두고 사용자 정보만 교체
    /// - refresh()와 달리 서버를 다시 부르지 않아서, 네트워크 문제로 로그인 화면이 바뀌는 일이 없음
    func updateCurrentUser(_ user: AppUser) {
        guard case .signedIn = state else { return }
        state = .signedIn(user)
    }

    func signOut() async {
        try? await services.auth.signOut()
        state = .signedOut
    }
}
