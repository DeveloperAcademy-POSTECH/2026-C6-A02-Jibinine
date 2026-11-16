//
//  PrimaryButtonStyle.swift
//  BookPizza
//
//  Created by kosoobin on 10/12/26.
//

import SwiftUI

/// 앱 공통 메인 버튼 스타일 (갈색 배경, 기본 높이 52 · 글자가 커지면 늘어남)
/// 사용: Button("로그인") { ... }.buttonStyle(.primary)
struct PrimaryButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = 16
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Font.Pretendard.headline)
            .foregroundStyle(Color.textOnAccent)
            // 글자 크기를 키우면(더 큰 텍스트) 줄바꿈되고 버튼 높이도 같이 늘어난다. 기본 크기에서는 높이 52 그대로
            .multilineTextAlignment(.center)
            .padding(.horizontal, ButtonLayout.horizontalPadding)
            .padding(.vertical, ButtonLayout.verticalPadding)
            .frame(maxWidth: .infinity, minHeight: ButtonLayout.minHeight)
            .background(
                isEnabled ? Color.actionPrimaryBackground : Color.actionDisabledBackground,
                in: RoundedRectangle(cornerRadius: cornerRadius)
            )
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// 공통 버튼(.primary / .secondary) 크기
/// - 높이는 최소값만 정한다: 기본 글자 크기에서는 52, 글자가 커지면 내용만큼 늘어난다
/// - 위아래 여백 14 + 글자(headline 16) 한 줄 ≈ 47 < 52 → 기본 크기에서는 최소 높이 52가 그대로 적용됨
enum ButtonLayout {
    static let minHeight: CGFloat = 52
    static let verticalPadding: CGFloat = 14
    /// 줄바꿈될 때 글자가 버튼 가장자리에 붙지 않게 (좁은 버튼에서 기본 크기 글자가 줄바꿈되지 않도록 작게 둔다)
    static let horizontalPadding: CGFloat = 8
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
        Button("초대코드로 참여하기") {}
            .buttonStyle(.primary)
            .frame(width: 160)
    }
    .padding()
}

#Preview("더 큰 텍스트 AX5") {
    VStack {
        Button("초대코드로 참여하기") {}
            .buttonStyle(.primary)
        Button("로그인") {}
            .buttonStyle(.primary)
            .frame(width: 160)
    }
    .padding()
    .dynamicTypeSize(.accessibility5)
}
