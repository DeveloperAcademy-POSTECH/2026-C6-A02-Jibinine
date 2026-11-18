//
//  VoiceHelpLanguage.swift
//  BookPizza
//
//  Created by kosoobin on 11/10/26.
//

import Foundation

/// 음성 도움말에서 쓰는 언어 (안내 음성 + 음성 인식)
/// - 앱 표시 언어가 영어면 영어, 그 밖에는 한국어
nonisolated enum VoiceHelpLanguage: String, Sendable {
    case korean
    case english

    /// 앱 언어 설정을 우선하고, 별도 설정이 없으면 지원하는 기기 언어를 따른다.
    /// - 테스트: 스킴 실행 인자에 `-AppleLanguages (en)`을 넣으면 기기 언어를 바꾸지 않고 영어로 확인할 수 있다
    static var current: VoiceHelpLanguage {
        language(forPreferredLanguages: Bundle.main.preferredLocalizations)
    }

    /// 기기 언어 목록의 첫 번째가 영어("en", "en-US", "en-KR" 등)면 영어, 나머지는 한국어
    static func language(forPreferredLanguages languages: [String]) -> VoiceHelpLanguage {
        guard let first = languages.first else { return .korean }
        let code = Locale(identifier: first).language.languageCode?.identifier
        return code == "en" ? .english : .korean
    }

    /// 음성 인식기와 말하기 목소리에 쓸 지역 식별자
    var localeIdentifier: String {
        switch self {
        case .korean: "ko-KR"
        case .english: "en-US"
        }
    }
}
