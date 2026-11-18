//
//  AuthService.swift
//  BookPizza
//
//  Created by kosoobin on 10/12/26.
//

import Foundation

/// 로그인한 계정 정보 (Firebase의 User를 앱에서 쓰기 쉬운 형태로 옮겨 담은 것)
/// - 계정(이메일, 인증 여부)은 AuthUser, 앱 프로필(닉네임, 독서 스타일)은 AppUser
/// - AuthUser.uid == AppUser.id
nonisolated struct AuthUser: Equatable, Sendable {
    let uid: String
    let email: String?
    let isEmailVerified: Bool
    /// 어떤 방식으로 가입했는지 (탈퇴 시 본인 확인 방법이 다름)
    let provider: AuthProvider
}

/// 로그인 방식
nonisolated enum AuthProvider: Equatable, Sendable {
    case email
    case apple
}

/// 로그인/회원가입 데이터 접근 (Firebase Auth)
nonisolated protocol AuthService: Sendable {
    /// 현재 로그인한 계정 (로그아웃 상태면 nil). 앱을 다시 켜도 로그인이 유지됨
    var currentUser: AuthUser? { get async }

    // MARK: - 이메일

    /// 회원가입: 계정 생성 후 바로 로그인 상태가 됨 (이메일 인증은 아직 안 된 상태)
    func signUp(email: String, password: String) async throws -> AuthUser

    /// 현재 계정 이메일로 인증 메일 발송
    func sendEmailVerification() async throws

    /// 서버에서 계정 정보 새로고침 (메일의 인증 링크를 눌렀는지 확인할 때)
    func reloadUser() async throws -> AuthUser

    /// 이메일 로그인
    func signIn(email: String, password: String) async throws -> AuthUser

    /// 비밀번호 찾기: 재설정 메일 발송
    func sendPasswordReset(email: String) async throws

    // MARK: - Apple

    /// Apple 로그인 (Sign in with Apple에서 받은 토큰과 nonce로 Firebase 로그인)
    func signInWithApple(idToken: String, nonce: String) async throws -> AuthUser

    // MARK: - 계정

    func signOut() async throws

    /// 본인 확인 (이메일 계정): 탈퇴처럼 민감한 작업 전에 비밀번호로 다시 로그인
    func reauthenticate(password: String) async throws

    /// 본인 확인 (Apple 계정): Apple 로그인 창으로 다시 로그인
    func reauthenticateWithApple(idToken: String, nonce: String) async throws

    /// Apple 토큰 철회 (App Store 규정: Apple 로그인 사용자가 탈퇴하면 필수)
    func revokeAppleToken(authorizationCode: String) async throws

    /// 탈퇴: Auth 계정 삭제 (users 문서·참여 방 정리는 호출하는 쪽에서 UserService/RoomService로 처리)
    func deleteAccount() async throws
}

/// 로그인/회원가입 에러 (화면에 바로 띄울 수 있는 한글 메시지 포함)
nonisolated enum AuthServiceError: LocalizedError, Equatable {
    case invalidEmail
    case wrongPassword
    case userNotFound
    case emailAlreadyInUse
    case weakPassword
    case emailNotVerified
    case requiresRecentLogin
    case tooManyRequests
    case notSignedIn
    case network
    case unknown

    var errorDescription: String? {
        switch self {
        case .invalidEmail: String(localized: "이메일 형식이 올바르지 않아요.")
        case .wrongPassword: String(localized: "이메일 또는 비밀번호가 맞지 않아요.")
        case .userNotFound: String(localized: "가입되지 않은 이메일이에요.")
        case .emailAlreadyInUse: String(localized: "이미 가입된 이메일이에요.")
        case .weakPassword: AuthValidator.passwordGuide
        case .emailNotVerified: String(localized: "이메일 인증을 완료해 주세요.")
        case .requiresRecentLogin: String(localized: "보안을 위해 다시 로그인한 뒤 시도해 주세요.")
        case .tooManyRequests: String(localized: "요청이 너무 많아요. 잠시 후 다시 시도해 주세요.")
        case .notSignedIn: String(localized: "로그인이 필요해요.")
        case .network: String(localized: "네트워크 연결을 확인해 주세요.")
        case .unknown: String(localized: "잠시 후 다시 시도해 주세요.")
        }
    }
}
