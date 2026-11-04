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

    /// VoiceOver에 전달하는 탭 이름.
    var title: String {
        switch self {
        case .home: "홈"
        case .exchange: "교환독서"
        case .bookcase: "책장"
        case .myPage: "마이페이지"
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
