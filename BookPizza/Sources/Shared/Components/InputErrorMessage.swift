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

    /// 안내 문구가 나타나고 사라지며 아래 칸이 밀리는 애니메이션 (동작 줄이기가 켜져 있으면 nil을 쓴다)
    static let appearanceAnimation: Animation = .easeInOut(duration: 0.25)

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
    /// 입력칸 바로 아래, 다음 내용과의 간격 안에 오입력 안내 문구를 겹쳐 띄운다
    /// - 문구가 생기거나 사라져도 레이아웃 크기가 그대로라 아래 내용이 밀리지 않는다
    /// - 다음 내용과의 간격이 spacing + 문구 한 줄 높이보다 넓은 곳에 쓴다
    /// - 큰 글씨(접근성 크기)에서는 문구가 간격보다 커져 겹치므로, 아래로 밀어내는 일반 배치로 바꾼다
    func inputErrorMessageOverlay(
        _ message: String?,
        accessibilityText: String? = nil,
        spacing: CGFloat = 8
    ) -> some View {
        modifier(InputErrorMessageOverlay(message: message, accessibilityText: accessibilityText, spacing: spacing))
    }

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

private struct InputErrorMessageOverlay: ViewModifier {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let message: String?
    let accessibilityText: String?
    let spacing: CGFloat

    func body(content: Content) -> some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: spacing) {
                    content
                    errorMessage
                }
            } else {
                content.overlay(alignment: .bottomLeading) {
                    errorMessage
                        // 문구의 윗변을 입력칸 아랫변에서 spacing만큼 아래에 둔다
                        .alignmentGuide(.bottom) { $0[.top] - spacing }
                }
            }
        }
        .animation(reduceMotion ? nil : InputErrorMessage.appearanceAnimation, value: message)
    }

    @ViewBuilder
    private var errorMessage: some View {
        if let message {
            InputErrorMessage(text: message, accessibilityText: accessibilityText)
                .fixedSize(horizontal: false, vertical: true)
                .transition(.opacity)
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
