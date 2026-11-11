//
//  AppTab.swift
//  BookPizza
//
//  Created by kosoobin on 10/6/26.
//

import SwiftUI

/// 메인 탭 종류 (홈 · 교환독서 · 책장 · 마이페이지)
enum AppTab: Hashable, CaseIterable {
    case home
    case exchange
    case bookcase
    case myPage

    var title: String {
        accessibilityTitle(isVoiceOverEnabled: false)
    }

    func accessibilityTitle(isVoiceOverEnabled: Bool) -> String {
        VoiceOverLocalization.string(titleResource, isVoiceOverEnabled: isVoiceOverEnabled)
    }

    private var titleResource: LocalizedStringResource {
        switch self {
        case .home:
            LocalizedStringResource("tab.home", defaultValue: "홈", table: "VoiceOver")
        case .exchange:
            LocalizedStringResource("tab.exchange", defaultValue: "교환독서", table: "VoiceOver")
        case .bookcase:
            LocalizedStringResource("tab.bookcase", defaultValue: "책장", table: "VoiceOver")
        case .myPage:
            LocalizedStringResource("tab.myPage", defaultValue: "마이페이지", table: "VoiceOver")
        }
    }

    /// 탭 아이콘. 선택 여부에 따라 채워진(선택) / 테두리(미선택) 이미지
    func icon(isSelected: Bool) -> Image {
        switch self {
        case .home:
            Image(isSelected ? "tab_home_selected" : "tab_home")
        case .exchange:
            Image(isSelected ? "tab_exchange_selected" : "tab_exchange")
        case .bookcase:
            Image(isSelected ? "tab_bookcase_selected" : "tab_bookcase")
        case .myPage:
            Image(isSelected ? "tab_mypage_selected" : "tab_mypage")
        }
    }
}
