//
//  FirebaseAuthService.swift
//  BookPizza
//
//  Created by kosoobin on 10/12/26.
//

import Foundation
import FirebaseAuth

/// Firebase Auth로 동작하는 AuthService
nonisolated struct FirebaseAuthService: AuthService {
    private var auth: Auth { Auth.auth() }

    var currentUser: AuthUser? {
        get async { auth.currentUser.map(AuthUser.init) }
    }

    // MARK: - 이메일

    func signUp(email: String, password: String) async throws -> AuthUser {
        try await convertingError {
            let result = try await auth.createUser(withEmail: email, password: password)
            return AuthUser(result.user)
        }
    }

    func sendEmailVerification() async throws {
        try await convertingError {
            guard let user = auth.currentUser else { throw AuthServiceError.notSignedIn }
            try await user.sendEmailVerification()
        }
    }

    func reloadUser() async throws -> AuthUser {
        try await convertingError {
            guard let user = auth.currentUser else { throw AuthServiceError.notSignedIn }
            try await user.reload()
            return AuthUser(auth.currentUser ?? user)
        }
    }

    func signIn(email: String, password: String) async throws -> AuthUser {
        try await convertingError {
            let result = try await auth.signIn(withEmail: email, password: password)
            return AuthUser(result.user)
        }
    }

    func sendPasswordReset(email: String) async throws {
        try await convertingError {
            try await auth.sendPasswordReset(withEmail: email)
        }
    }

    // MARK: - Apple

    func signInWithApple(idToken: String, nonce: String) async throws -> AuthUser {
        try await convertingError {
            let credential = OAuthProvider.appleCredential(withIDToken: idToken, rawNonce: nonce, fullName: nil)
            let result = try await auth.signIn(with: credential)
            return AuthUser(result.user)
        }
    }

    // MARK: - 계정

    func signOut() async throws {
        await DiscussionPushService.shared.unregisterForCurrentAccount()
        try await convertingError {
            try auth.signOut()
        }
    }

    func reauthenticate(password: String) async throws {
        try await convertingError {
            guard let user = auth.currentUser, let email = user.email else { throw AuthServiceError.notSignedIn }
            let credential = EmailAuthProvider.credential(withEmail: email, password: password)
            _ = try await user.reauthenticate(with: credential)
        }
    }

    func reauthenticateWithApple(idToken: String, nonce: String) async throws {
        try await convertingError {
            guard let user = auth.currentUser else { throw AuthServiceError.notSignedIn }
            let credential = OAuthProvider.appleCredential(withIDToken: idToken, rawNonce: nonce, fullName: nil)
            _ = try await user.reauthenticate(with: credential)
        }
    }

    func revokeAppleToken(authorizationCode: String) async throws {
        try await convertingError {
            try await auth.revokeToken(withAuthorizationCode: authorizationCode)
        }
    }

    func deleteAccount() async throws {
        await DiscussionPushService.shared.unregisterForCurrentAccount()
        try await convertingError {
            guard let user = auth.currentUser else { throw AuthServiceError.notSignedIn }
            try await user.delete()
        }
    }

    // MARK: - Private

    /// Firebase 에러를 AuthServiceError로 바꿔서 던진다 (화면에서는 한글 메시지만 쓰면 됨)
    private func convertingError<T>(_ action: () async throws -> T) async throws -> T {
        do {
            return try await action()
        } catch {
            throw AuthServiceError(firebaseError: error)
        }
    }
}

// MARK: - 변환

nonisolated private extension AuthUser {
    init(_ user: User) {
        let isApple = user.providerData.contains { $0.providerID == "apple.com" }
        self.init(
            uid: user.uid,
            email: user.email,
            isEmailVerified: user.isEmailVerified,
            provider: isApple ? .apple : .email
        )
    }
}

nonisolated private extension AuthServiceError {
    init(firebaseError error: Error) {
        if let error = error as? AuthServiceError {
            self = error
            return
        }
        guard let code = AuthErrorCode(rawValue: (error as NSError).code) else {
            self = .unknown
            return
        }
        switch code {
        case .invalidEmail: self = .invalidEmail
        case .wrongPassword, .invalidCredential: self = .wrongPassword
        case .userNotFound: self = .userNotFound
        case .emailAlreadyInUse: self = .emailAlreadyInUse
        case .weakPassword, .passwordDoesNotMeetRequirements: self = .weakPassword
        case .tooManyRequests: self = .tooManyRequests
        case .requiresRecentLogin: self = .requiresRecentLogin
        case .networkError: self = .network
        default: self = .unknown
        }
    }
}
