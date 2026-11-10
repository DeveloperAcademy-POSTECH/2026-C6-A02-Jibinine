//
//  VoiceHelpLanguage.swift
//  BookPizza
//
//  Created by kosoobin on 11/10/26.
//

import Foundation

/// 음성 도움말에서 쓰는 언어 (안내 음성 + 음성 인식)
/// - 기기 언어가 영어면 영어, 그 밖에는 한국어
/// - 화면 문구는 그대로 한국어이고, 음성 도움말만 언어를 따라간다
nonisolated enum VoiceHelpLanguage: String, Sendable {
    case korean
    case english

    /// 지금 기기 언어 기준
    /// - 앱에 영어 현지화가 없어서 Bundle.main.preferredLocalizations는 항상 "ko"가 나온다
    ///   → 앱 언어가 아니라 사용자가 설정한 기기 언어 목록(Locale.preferredLanguages)을 직접 본다
    /// - 테스트: 스킴 실행 인자에 `-AppleLanguages (en)`을 넣으면 기기 언어를 바꾸지 않고 영어로 확인할 수 있다
    static var current: VoiceHelpLanguage {
        language(forPreferredLanguages: Locale.preferredLanguages)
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
