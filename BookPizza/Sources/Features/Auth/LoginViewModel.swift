//
//  LoginViewModel.swift
//  BookPizza
//
//  Created by kosoobin on 10/12/26.
//

import Foundation
import Observation

/// 로그인 화면 상태와 로직
@Observable
final class LoginViewModel {
    // MARK: - 입력

    var email = ""
    var password = ""

    // MARK: - 상태

    private(set) var isLoading = false
    /// 값이 있으면 에러 알럿 표시
    var errorMessage: String?

    /// 로그인 버튼 활성화 조건
    var canSignIn: Bool {
        !trimmedEmail.isEmpty && !password.isEmpty && !isLoading
    }

    private var trimmedEmail: String {
        email.trimmingCharacters(in: .whitespaces)
    }

    private let authService: any AuthService
    /// Apple 로그인 창이 떠 있는 동안 살아 있어야 해서 프로퍼티로 보관
    private let appleSignIn = AppleSignInCoordinator()

    init(authService: any AuthService) {
        self.authService = authService
    }

    // MARK: - 액션

    /// 이메일 로그인. 성공하면 true (화면에서 session.refresh() 호출)
    func signIn() async -> Bool {
        guard canSignIn else { return false }
        isLoading = true
        defer { isLoading = false }

        do {
            _ = try await PerformanceSignpost.measureLoading("EmailAuthSignIn") {
                try await authService.signIn(email: trimmedEmail, password: password)
            }
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// Apple 로그인. 성공하면 true (화면에서 session.refresh() 호출)
    /// - 처음 로그인한 사용자는 AppUser가 없으므로 refresh() 후 프로필 설정 화면으로 간다.
    func signInWithApple() async -> Bool {
        guard !isLoading else { return false }
        isLoading = true
        defer { isLoading = false }

        do {
            let credential = try await PerformanceSignpost.measureLoading("AppleAuthorization") {
                try await appleSignIn.signIn()
            }
            _ = try await PerformanceSignpost.measureLoading("AppleAuthSignIn") {
                try await authService.signInWithApple(idToken: credential.idToken, nonce: credential.nonce)
            }
            return true
        } catch AppleSignInCoordinator.SignInError.canceled {
            return false // 사용자가 창을 닫은 경우: 알럿 없이 조용히 종료
        } catch AppleSignInCoordinator.SignInError.failed {
            errorMessage = String(localized: "Apple 로그인에 실패했어요. 잠시 후 다시 시도해 주세요.")
            return false
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
