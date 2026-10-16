//
//  AuthTextField.swift
//  BookPizza
//
//  Created by kosoobin on 10/12/26.
//

import SwiftUI

/// 로그인/회원가입 입력창 (높이 52, 둥근 회색 배경)
/// - isSecure: true면 비밀번호 입력창 (오른쪽 눈 아이콘으로 표시/숨김 전환)
struct AuthTextField: View {
    let placeholder: String
    @Binding var text: String
    var isSecure: Bool = false

    @State private var isTextVisible = false

    var body: some View {
        HStack(spacing: 8) {
            Group {
                if isSecure && !isTextVisible {
                    SecureField("", text: $text, prompt: prompt)
                } else {
                    TextField("", text: $text, prompt: prompt)
                }
            }
            .font(Font.Pretendard.body)
            .foregroundStyle(Color.textPrimary)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()

            if isSecure {
                Button {
                    isTextVisible.toggle()
                } label: {
                    Image(isTextVisible ? "eye-on" : "eye-off")
                        .renderingMode(.template)
                        .foregroundStyle(Color.iconSecondary)
                        .frame(width: 24, height: 24)
                }
                .accessibilityLabel(isTextVisible ? "비밀번호 숨기기" : "비밀번호 보기")
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
        .background(Color.surfaceInput, in: RoundedRectangle(cornerRadius: 16))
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
