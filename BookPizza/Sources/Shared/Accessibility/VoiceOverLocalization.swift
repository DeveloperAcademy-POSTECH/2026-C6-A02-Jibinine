//
//  VoiceOverLocalization.swift
//  BookPizza
//
//  Created by JISEOK SONG on 11/10/26.
//

import SwiftUI

/// VoiceOver 문구의 조회 언어를 화면 현지화와 별도로 선택한다.
nonisolated struct VoiceOverLocalization {
    private let language: VoiceHelpLanguage

    var locale: Locale { Locale(identifier: language.localeIdentifier) }

    init(isVoiceOverEnabled: Bool) {
        language = isVoiceOverEnabled ? .current : .korean
    }

    func callAsFunction(_ key: StaticString, _ defaultValue: String.LocalizationValue) -> String {
        self(LocalizedStringResource(key, defaultValue: defaultValue, table: "VoiceOver"))
    }

    static func string(_ resource: LocalizedStringResource, isVoiceOverEnabled: Bool) -> String {
        Self(isVoiceOverEnabled: isVoiceOverEnabled)(resource)
    }

    func callAsFunction(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }
}

extension EnvironmentValues {
    var voiceOverLocalization: VoiceOverLocalization {
        VoiceOverLocalization(isVoiceOverEnabled: accessibilityVoiceOverEnabled)
    }
}
