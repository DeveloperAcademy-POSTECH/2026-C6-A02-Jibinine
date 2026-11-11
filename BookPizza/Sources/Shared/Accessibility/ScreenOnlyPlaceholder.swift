//
//  ScreenOnlyPlaceholder.swift
//  BookPizza
//
//  Created by kosoobin on 11/11/26.
//

import SwiftUI

extension View {
    /// 입력칸의 placeholder를 화면에만 그린다 (VoiceOver에서는 숨김)
    /// - TextField("placeholder", …)처럼 placeholder를 넘기면, VoiceOver가 라벨을 읽은 뒤 placeholder를 한 번 더 읽는다
    ///   → 영어 VoiceOver 모드에서 라벨은 영어인데 placeholder가 한국어로 섞여 나온다
    /// - 그래서 입력칸에는 TextField("", …)로 placeholder를 비우고, 이 modifier로 화면에만 보이게 한다
    ///   (VoiceOver는 accessibilityLabel로 단 영어/한국어 라벨만 읽는다)
    /// - 입력칸 바로 뒤에 붙인다: 입력칸 자기 영역 기준으로 겹쳐 그리고, 뒤에 오는 .font는 placeholder에도 적용된다
    /// - isShown: 보통 입력값이 비어 있을 때 (text.isEmpty)
    /// - alignment: 한 줄 입력칸은 .leading, 여러 줄(axis: .vertical) 입력칸은 .topLeading
    func screenOnlyPlaceholder(
        _ placeholder: String,
        isShown: Bool,
        alignment: Alignment = .leading
    ) -> some View {
        overlay(alignment: alignment) {
            if isShown {
                Text(placeholder)
                    .foregroundStyle(Color.textTertiary)
                    .allowsHitTesting(false) // 눌러도 아래 입력칸이 포커스를 받게
                    .accessibilityHidden(true)
            }
        }
    }
}
