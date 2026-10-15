//
//  MockAuthService.swift
//  BookPizza
//
//  Created by kosoobin on 10/12/26.
//

import Foundation

/// 목업으로 동작하는 AuthService (프리뷰, Firebase 없이 화면 작업할 때)
/// - 테스트 계정: test@bookpizza.com / 12345678a (uid = "user-1", AppUser.mock과 연결됨)
/// - 인증 메일을 보낸 뒤 reloadUser()를 부르면 인증 완료로 처리
actor MockAuthService: AuthService {
    private struct Account {
        let uid: String
        var password: String
        var isEmailVerified: Bool
        var provider: AuthProvider = .email
    }

    /// key: 이메일
    private var accounts: [String: Account] = [
        "test@bookpizza.com": Account(uid: "user-1", password: "12345678a", isEmailVerified: true)
    ]
    private var signedInEmail: String?

    /// - Parameter isSignedIn: true면 테스트 계정으로 로그인된 상태로 시작
    init(isSignedIn: Bool = true) {
        signedInEmail = isSignedIn ? "test@bookpizza.com" : nil
    }

    var currentUser: AuthUser? {
        get async {
            guard let email = signedInEmail else { return nil }
            return authUser(email: email)
        }
    }

    // MARK: - 이메일

    func signUp(email: String, password: String) async throws -> AuthUser {
        guard AuthValidator.isValidEmail(email) else { throw AuthServiceError.invalidEmail }
        guard AuthValidator.isValidPassword(password) else { throw AuthServiceError.weakPassword }
        guard accounts[email] == nil else { throw AuthServiceError.emailAlreadyInUse }

        accounts[email] = Account(uid: UUID().uuidString, password: password, isEmailVerified: false)
        signedInEmail = email
        return try signedInUser()
    }

    func sendEmailVerification() async throws {
        _ = try signedInUser()
    }

    func reloadUser() async throws -> AuthUser {
        guard let email = signedInEmail else { throw AuthServiceError.notSignedIn }
        accounts[email]?.isEmailVerified = true // 목업: 링크를 눌렀다고 가정
        return try signedInUser()
    }

    func signIn(email: String, password: String) async throws -> AuthUser {
        guard let account = accounts[email] else { throw AuthServiceError.userNotFound }
        guard account.password == password else { throw AuthServiceError.wrongPassword }
        signedInEmail = email
        return try signedInUser()
    }

    func sendPasswordReset(email: String) async throws {
        // Firebase(이메일 열거 보호)와 동일하게, 가입 안 된 이메일이어도 성공 처리
    }

    // MARK: - Apple

    func signInWithApple(idToken: String, nonce: String) async throws -> AuthUser {
        let email = "apple@privaterelay.appleid.com"
        if accounts[email] == nil {
            accounts[email] = Account(uid: UUID().uuidString, password: "", isEmailVerified: true, provider: .apple)
        }
        signedInEmail = email
        return try signedInUser()
    }

    // MARK: - 계정

    func signOut() async throws {
        signedInEmail = nil
    }

    func reauthenticate(password: String) async throws {
        guard let email = signedInEmail, let account = accounts[email] else { throw AuthServiceError.notSignedIn }
        guard account.password == password else { throw AuthServiceError.wrongPassword }
    }

    func reauthenticateWithApple(idToken: String, nonce: String) async throws {
        _ = try signedInUser()
    }

    func revokeAppleToken(authorizationCode: String) async throws {}

    func deleteAccount() async throws {
        guard let email = signedInEmail else { throw AuthServiceError.notSignedIn }
        accounts[email] = nil
        signedInEmail = nil
    }

    // MARK: - Private

    private func authUser(email: String) -> AuthUser? {
        guard let account = accounts[email] else { return nil }
        return AuthUser(
            uid: account.uid,
            email: email,
            isEmailVerified: account.isEmailVerified,
            provider: account.provider
        )
    }

    private func signedInUser() throws -> AuthUser {
        guard let email = signedInEmail, let user = authUser(email: email) else {
            throw AuthServiceError.notSignedIn
        }
        return user
    }
}
