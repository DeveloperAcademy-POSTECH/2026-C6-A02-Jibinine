//
//  SignUpConsentStore.swift
//  BookPizza
//
//  Created by kosoobin on 11/2/26.
//

import Foundation

/// 가입 안내·동의 기록 (이 기기에 저장)
/// - 동의는 계정이 생기기 전에 받기 때문에, 프로필(users 문서)을 만들 때까지 기기에 기억해 둔다
///   → 이메일 인증 중 앱을 껐다 켜도 동의를 다시 묻지 않는다
/// - 가입 한 번에만 쓰는 기록이다: 프로필을 만들거나(가입 완료) 로그아웃하면 지운다
///   → 같은 기기에서 다른 사람이 새로 가입할 때 앞 사람의 동의 기록으로 동의 화면을 건너뛰지 않게
/// - 동의한 문서의 시행일(PolicyInfo.effectiveDate)을 저장해서, 약관이 바뀌면 자연스럽게 다시 동의를 받는다
/// - 서버의 동의 기록(termsVersion, termsAgreedAt)은 프로필을 만들 때 따로 저장한다 (ProfileSetupViewModel)
nonisolated enum SignUpConsentStore {
    private static let agreedVersionKey = "signUpConsentAgreedVersion" // 키 값

    /// 지금 시행 중인 문서에 이 기기에서 동의했는지
    static var hasAgreedToCurrentVersion: Bool {
        UserDefaults.standard.string(forKey: agreedVersionKey) == PolicyInfo.effectiveDate // 문자열로 사물함에서 꺼내기
        // 날짜를 넣어뒀기 때문에 버전이 바뀌거나 그러면 새로 동의를 받아야 됨.
        // 아니면 그냥 nil 값도 동의를 안한거기 때문에 동의를 받아야 함.
    }

    /// 가입 안내·동의 화면에서 "동의하고 계속"을 눌렀을 때 기록
    static func recordAgreement() {
        UserDefaults.standard.set(PolicyInfo.effectiveDate, forKey: agreedVersionKey) // UserDefaults 라는 사물함에 넣기. 날짜를 넣음
    }

    /// 기기의 동의 기록을 지운다 (가입 완료, 로그아웃 시)
    /// - 서버의 동의 기록(users 문서의 termsVersion)은 그대로 남는다
    static func clearAgreement() {
        UserDefaults.standard.removeObject(forKey: agreedVersionKey)
    }
}
