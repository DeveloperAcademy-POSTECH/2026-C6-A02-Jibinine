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

    enum PasswordIssue {
        case requirements
        case mismatch

        var message: String {
            switch self {
            case .requirements: AuthValidator.passwordGuide
            case .mismatch: "비밀번호가 일치하지 않아요."
            }
        }
    }

    var passwordIssue: PasswordIssue? {
        if !password.isEmpty, !AuthValidator.isValidPassword(password) { return .requirements }
        if !passwordConfirm.isEmpty, password != passwordConfirm { return .mismatch }
        return nil
    }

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
