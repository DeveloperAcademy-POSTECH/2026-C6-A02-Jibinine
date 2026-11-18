//
//  SignUpViewModel.swift
//  BookPizza
//
//  Created by kosoobin on 10/13/26.
//

import Foundation
import Observation

/// 회원가입 화면 상태와 로직
@Observable
final class SignUpViewModel {
    // MARK: - 입력

    var email = ""
    var password = ""
    var passwordConfirm = ""

    // MARK: - 상태

    private(set) var isLoading = false
    var errorMessage: String?

    /// 입력한 뒤 형식이 틀렸을 때만 보여줄 안내 문구 (빈 칸일 때는 nil)
    var emailError: String? {
        guard !trimmedEmail.isEmpty, !AuthValidator.isValidEmail(trimmedEmail) else { return nil }
        return AuthServiceError.invalidEmail.errorDescription
    }

    /// 비밀번호 칸 안내: 입력한 뒤 규칙(영문, 숫자 포함 8자 이상)에 맞지 않을 때만 (빈 칸일 때는 nil)
    var passwordError: String? {
        guard !password.isEmpty, !AuthValidator.isValidPassword(password) else { return nil }
        return AuthValidator.passwordGuide
    }

    /// 비밀번호 재입력 칸 안내: 재입력한 값이 비밀번호와 다를 때만 (빈 칸일 때는 nil)
    /// - 비밀번호 칸 안내와 따로 두어서, 어느 칸이 틀렸는지 각 칸 아래에서 알 수 있게 한다
    var passwordConfirmError: String? {
        guard !passwordConfirm.isEmpty, password != passwordConfirm else { return nil }
        return Self.passwordMismatchMessage
    }

    static let passwordMismatchMessage = String(localized: "입력하신 비밀번호와 일치하지 않아요.")

    /// "다음" 버튼 활성화 조건
    var canSignUp: Bool {
        AuthValidator.isValidEmail(trimmedEmail)
            && AuthValidator.isValidPassword(password)
            && password == passwordConfirm
            && !isLoading
    }

    private var trimmedEmail: String {
        email.trimmingCharacters(in: .whitespaces) // 공백 제거
    }

    private let authService: any AuthService

    init(authService: any AuthService) {
        self.authService = authService
    }

    // MARK: - 액션

    /// 계정 생성 + 인증 메일 발송. 성공하면 true (화면에서 session.refresh() 호출 → 이메일 인증 화면으로)
    func signUp() async -> Bool {
        guard canSignUp else { return false }
        isLoading = true
        defer { isLoading = false }

        do {
            _ = try await authService.signUp(email: trimmedEmail, password: password)
            // 메일 발송이 실패해도 가입은 된 상태 → 인증 화면에서 다시 보낼 수 있으므로 무시
            try? await authService.sendEmailVerification()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
