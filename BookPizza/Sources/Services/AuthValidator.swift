//
//  AuthValidator.swift
//  BookPizza
//
//  Created by kosoobin on 10/13/26.
//

import Foundation

/// 이메일·비밀번호 입력 규칙 (화면 안내와 Mock 검사에서 같이 사용)
/// - 비밀번호 규칙은 Firebase 콘솔의 비밀번호 정책(영문+숫자, 8자 이상)과 맞춰야 한다.
nonisolated enum AuthValidator {
    static let passwordGuide = String(localized: "영문, 숫자를 포함해 8자 이상 입력해 주세요.")

    static func isValidEmail(_ email: String) -> Bool {
        email.wholeMatch(of: #/[^\s@]+@[^\s@]+\.[^\s@]+/#) != nil
    }

    static func isValidPassword(_ password: String) -> Bool {
        password.count >= 8
            && password.contains { $0.isASCII && $0.isLetter }
            && password.contains { $0.isNumber }
    }
}
