//
//  VoiceOverLocalization.swift
//  BookPizza
//
//  Created by JISEOK SONG on 11/10/26.
//

import SwiftUI

/// 접근성 문구는 별도 카탈로그에서 가져오되, 화면과 같은 앱 표시 언어로 안내한다.
nonisolated struct VoiceOverLocalization {
    private let language: VoiceHelpLanguage

    var locale: Locale { Locale(identifier: language.localeIdentifier) }

    init() {
        language = .current
    }

    func callAsFunction(_ key: StaticString, _ defaultValue: String.LocalizationValue) -> String {
        self(LocalizedStringResource(key, defaultValue: defaultValue, table: "VoiceOver"))
    }

    static func string(_ resource: LocalizedStringResource) -> String {
        Self()(resource)
    }

    func callAsFunction(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }
}

extension EnvironmentValues {
    var voiceOverLocalization: VoiceOverLocalization {
        VoiceOverLocalization()
    }
}

extension View {
    /// 시스템 제목으로 변환되면서 접근성 라벨이 사라지지 않도록 제목 뷰를 직접 제공한다.
    func voiceOverNavigationTitle(_ title: String, accessibilityTitle: String) -> some View {
        navigationTitle("")
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(verbatim: title)
                        .font(.headline)
                        .accessibilityLabel(accessibilityTitle)
                        .accessibilityAddTraits(.isHeader)
                }
            }
    }
}
