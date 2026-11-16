//
//  AuthTextField.swift
//  BookPizza
//
//  Created by kosoobin on 10/12/26.
//

import SwiftUI

/// 로그인/회원가입 입력창 (기본 높이 52 · 글자가 커지면 늘어남, 둥근 회색 배경)
/// - isSecure: true면 비밀번호 입력창 (오른쪽 눈 아이콘으로 표시/숨김 전환)
/// - maxLength: 최대 글자 수 (nil이면 제한 없음). 넘게 입력하면 바로 잘라서 화면에도 보이지 않게 함
struct AuthTextField: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    let placeholder: String
    @Binding var text: String
    var isSecure: Bool = false
    var maxLength: Int? = nil
    /// VoiceOver로 읽을 칸 이름. placeholder가 예시("example@ex.com")일 때 지정한다 (없으면 placeholder를 읽음)
    var fieldName: String? = nil
    /// VoiceOver 힌트: 입력 규칙 등 (예: "영문, 숫자 포함 8자 이상")
    var fieldHint: String? = nil
    /// 오입력 상태면 테두리를 안내 문구와 같은 색으로 그린다
    var isInvalid: Bool = false

    @State private var isTextVisible = false
    /// 눈 아이콘 크기: 기본 24, 글자 크기(본문 기준)에 맞춰 같이 커진다
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 24

    var body: some View {
        HStack(spacing: 8) {
            // prompt(placeholder)를 입력칸에 넘기면 VoiceOver가 "라벨, placeholder"로 같은 말을 두 번 읽는다
            // → placeholder는 직접 그리고(VoiceOver에서는 숨김), 입력칸에는 라벨만 둔다
            // - overlay가 아니라 ZStack에 둬서, 글자가 커져 placeholder가 두 줄이 되면 입력창 높이도 같이 늘어난다
            ZStack(alignment: .leading) {
                if text.isEmpty {
                    prompt
                        .fixedSize(horizontal: false, vertical: true)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }

                Group {
                    if isSecure && !isTextVisible {
                        SecureField("", text: $text)
                    } else {
                        TextField("", text: $text)
                    }
                }
                .foregroundStyle(Color.textPrimary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                // 제목이 ""이라 라벨이 없으면 무슨 칸인지 들리지 않는다 → 칸 이름을 라벨로 고정
                .accessibilityLabel(fieldName ?? placeholder)
                .accessibilityHint(fieldHint ?? "")
            }
            .font(Font.Pretendard.body)

            if isSecure {
                Button {
                    isTextVisible.toggle()
                } label: {
                    Image(isTextVisible ? "eye-on" : "eye-off")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .accessibilityHidden(true)
                        .foregroundStyle(Color.iconSecondary)
                        .frame(width: iconSize, height: iconSize)
                }
                .accessibilityLabel(isTextVisible
                    ? voiceOver("auth.field.hidePassword", "비밀번호 숨기기")
                    : voiceOver("auth.field.showPassword", "비밀번호 보기"))
            }
        }
        .padding(.horizontal, 16)
        // 기본 글자 크기에서는 높이 52 그대로, 글자가 커지면 내용만큼 늘어난다
        .padding(.vertical, 14)
        .frame(minHeight: 52)
        .background(Color.surfaceInput, in: RoundedRectangle(cornerRadius: 16))
        .inputErrorBorder(isInvalid)
        // ViewModel(didSet)에서 바로 자르면 값이 "이전과 같아져서" 입력창이 다시 그려지지 않고 넘친 글자가 화면에 남는다.
        // 그래서 넘친 값이 먼저 들어온 다음(값 변화), 여기서 한 번 더 바꿔서 입력창이 잘린 값으로 다시 그려지게 한다.
        .onChange(of: text) { _, newValue in
            guard let maxLength, newValue.count > maxLength else { return }
            text = String(newValue.prefix(maxLength))
        }
    }

    private var prompt: Text {
        Text(placeholder).foregroundStyle(Color.textTertiary)
    }
}

#Preview {
    @Previewable @State var email = ""
    @Previewable @State var password = "12345678a"
    VStack(spacing: 12) {
        AuthTextField(placeholder: "이메일 주소", text: $email)
        AuthTextField(placeholder: "비밀번호", text: $password, isSecure: true)
    }
    .padding()
}

#Preview("더 큰 텍스트 AX5") {
    @Previewable @State var email = ""
    @Previewable @State var password = "12345678a"
    VStack(spacing: 12) {
        AuthTextField(placeholder: "닉네임 (최대 10자)", text: $email)
        AuthTextField(placeholder: "비밀번호", text: $password, isSecure: true)
    }
    .padding()
    .dynamicTypeSize(.accessibility5)
}
