//
//  SecondaryButtonStyle.swift
//  BookPizza
//
//  Created by kosoobin on 10/16/26.
//

import SwiftUI

/// 앱 공통 보조 버튼 스타일 (common150 배경, accent 전경, 기본 높이 52 · 글자가 커지면 늘어남)
/// 메인 버튼(.primary) 아래에 함께 쓰는 두 번째 버튼용
/// 사용: Button("메일 재전송") { ... }.buttonStyle(.secondary)
struct SecondaryButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = 16
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Font.Pretendard.headline)
            .foregroundStyle(isEnabled ? Color.textAccent : Color.textOnAccent)
            // 글자 크기를 키우면(더 큰 텍스트) 줄바꿈되고 버튼 높이도 같이 늘어난다. 기본 크기에서는 높이 52 그대로
            .multilineTextAlignment(.center)
            .padding(.horizontal, ButtonLayout.horizontalPadding)
            .padding(.vertical, ButtonLayout.verticalPadding)
            .frame(maxWidth: .infinity, minHeight: ButtonLayout.minHeight)
            .background(
                isEnabled ? Color.actionSecondaryBackground : Color.actionDisabledBackground,
                in: RoundedRectangle(cornerRadius: cornerRadius)
            )
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }

    static func secondary(cornerRadius: CGFloat) -> SecondaryButtonStyle {
        SecondaryButtonStyle(cornerRadius: cornerRadius)
    }
}

#Preview {
    VStack {
        Button("메일 재전송") {}
            .buttonStyle(.secondary)
        Button("메일 재전송") {}
            .buttonStyle(.secondary)
            .disabled(true)
    }
    .padding()
}
