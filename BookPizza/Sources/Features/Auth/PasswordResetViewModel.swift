//
//  PasswordResetViewModel.swift
//  BookPizza
//
//  Created by kosoobin on 10/13/26.
//

import Foundation
import Observation

/// 비밀번호 찾기 화면 상태와 로직
@Observable
final class PasswordResetViewModel {
    var email = ""

    private(set) var isLoading = false
    /// true면 "메일을 보냈어요" 알럿 표시
    var isSent = false
    var errorMessage: String?

    var canSend: Bool {
        AuthValidator.isValidEmail(trimmedEmail) && !isLoading
    }

    var trimmedEmail: String {
        email.trimmingCharacters(in: .whitespaces)
    }

    private let authService: any AuthService

    init(authService: any AuthService) {
        self.authService = authService
    }

    /// 재설정 메일 발송. 보안 설정상 가입 안 된 이메일이어도 성공으로 처리된다.
    func sendResetMail() async {
        guard canSend else { return }
        isLoading = true
        defer { isLoading = false }

        do {
            try await authService.sendPasswordReset(email: trimmedEmail)
            isSent = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
