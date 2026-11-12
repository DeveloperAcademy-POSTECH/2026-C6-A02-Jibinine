//
//  PrimaryButtonStyle.swift
//  BookPizza
//
//  Created by kosoobin on 10/12/26.
//

import SwiftUI

/// 앱 공통 메인 버튼 스타일 (갈색 배경, 높이 52)
/// 사용: Button("로그인") { ... }.buttonStyle(.primary)
struct PrimaryButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = 16
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Font.Pretendard.headline)
            .foregroundStyle(Color.textOnAccent)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(
                isEnabled ? Color.actionPrimaryBackground : Color.actionDisabledBackground,
                in: RoundedRectangle(cornerRadius: cornerRadius)
            )
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }

    static func primary(cornerRadius: CGFloat) -> PrimaryButtonStyle {
        PrimaryButtonStyle(cornerRadius: cornerRadius)
    }
}

#Preview {
    VStack {
        Button("로그인") {}
            .buttonStyle(.primary)
        Button("로그인") {}
            .buttonStyle(.primary)
            .disabled(true)
    }
    .padding()
}
