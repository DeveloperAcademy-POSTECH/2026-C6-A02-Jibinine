//
//  VoiceOverLocalization.swift
//  BookPizza
//
//  Created by JISEOK SONG on 11/10/26.
//

import Foundation

/// VoiceOver 문구의 조회 언어를 화면 현지화와 별도로 선택한다.
nonisolated enum VoiceOverLocalization {
    static func string(_ resource: LocalizedStringResource, isVoiceOverEnabled: Bool) -> String {
        let language: VoiceHelpLanguage = isVoiceOverEnabled ? .current : .korean
        var resource = resource
        resource.locale = Locale(identifier: language.localeIdentifier)
        return String(localized: resource)
    }
}
