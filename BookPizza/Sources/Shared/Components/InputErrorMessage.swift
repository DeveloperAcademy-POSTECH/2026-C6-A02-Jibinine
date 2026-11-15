//
//  InputErrorMessage.swift
//  BookPizza
//

import SwiftUI

/// 입력칸 아래 오입력 안내 문구
/// - 색을 구별하기 어려워도 오류임을 알 수 있게 문구 앞에 경고 아이콘(triangle-alert)을 같은 색으로 둔다
/// - accessibilityText: VoiceOver로 읽을 문구 (없으면 화면 문구를 읽음). 앞에 "오류:"를 붙여 읽는다
struct InputErrorMessage: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @ScaledMetric(relativeTo: .caption) private var iconSize: CGFloat = 16

    let text: String
    var accessibilityText: String? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            Image("triangle-alert")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: iconSize, height: iconSize)
                // 첫 줄 글자 높이(14pt 기준 약 17pt)의 가운데에 맞춘다
                .padding(.top, iconSize * 0.06)
                .accessibilityHidden(true)

            Text(text)
                .font(Font.Pretendard.caption)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color.textError)
        .accessibilityElement(children: .ignore)
        // 화면에서는 색과 아이콘으로 오류임을 알 수 있지만, 소리로는 알 수 없어서 "오류"를 붙인다
        .accessibilityLabel(voiceOver("auth.field.error", "오류: \(accessibilityText ?? text)"))
    }
}

extension View {
    /// 오입력일 때 입력칸 테두리를 안내 문구와 같은 색으로 그린다
    /// - 배경(.background) 뒤에 붙여서 입력칸 모양과 같은 둥근 사각형 테두리를 그린다
    func inputErrorBorder(_ isShown: Bool, cornerRadius: CGFloat = 16) -> some View {
        overlay {
            if isShown {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(Color.borderError, lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 8) {
        Text("example@ex.com")
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(Color.surfaceInput, in: RoundedRectangle(cornerRadius: 16))
            .inputErrorBorder(true)
        InputErrorMessage(text: "이메일 형식이 올바르지 않아요.")
    }
    .padding()
}
