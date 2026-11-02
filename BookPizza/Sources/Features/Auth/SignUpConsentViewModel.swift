//
//  SignUpConsentViewModel.swift
//  BookPizza
//
//  Created by kosoobin on 11/2/26.
//

import Foundation
import Observation

/// 가입 안내·동의 화면 상태 (필수 동의 3개 + 전체 동의)
@Observable
final class SignUpConsentViewModel {
    // MARK: - 필수 동의 항목

    var isAgeConfirmed = false
    var isTermsAgreed = false
    var isPersonalInfoAgreed = false

    /// 전체 동의하기: 세 항목이 모두 켜져 있으면 체크 표시. 누르면 세 항목을 한꺼번에 켜거나 끈다
    var isAllAgreed: Bool {
        get { isAgeConfirmed && isTermsAgreed && isPersonalInfoAgreed }
        set {
            isAgeConfirmed = newValue
            isTermsAgreed = newValue
            isPersonalInfoAgreed = newValue
        }
    }

    /// "동의하고 계속" 버튼 활성화 조건 (모두 필수 항목이라 전체 동의와 같다)
    var canContinue: Bool { isAllAgreed }
}
