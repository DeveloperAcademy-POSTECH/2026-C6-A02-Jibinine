//
//  PasswordResetView.swift
//  BookPizza
//
//  Created by kosoobin on 10/12/26.
//

import SwiftUI

/// 비밀번호 찾기 화면 (이메일 입력 → 재설정 메일 전송)
struct PasswordResetView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.voiceOverLocalization) private var voiceOver
    @State private var viewModel: PasswordResetViewModel

    init(viewModel: PasswordResetViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        @Bindable var viewModel = viewModel

        AuthFormScaffold(
            title: String(localized: "비밀번호 찾기"),
            buttonTitle: String(localized: "전송하기"),
            spokenTitle: voiceOver("auth.reset.title", "비밀번호 찾기"),
            spokenButtonTitle: voiceOver("auth.reset.send", "전송하기"),
            isButtonEnabled: viewModel.canSend,
            isLoading: viewModel.isLoading
        ) {
            Task { await viewModel.sendResetMail() }
        } content: {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("회원가입한 이메일 주소를 입력해 주세요.")
                        .font(Font.Pretendard.headline)
                        .foregroundStyle(Color.textPrimary)
                        .accessibilityLabel(voiceOver("auth.reset.email", "회원가입한 이메일 주소를 입력해 주세요."))
                    Text("해당 메일로 비밀번호 재설정 메일을 보내드릴게요.")
                        .font(Font.Pretendard.caption2)
                        .foregroundStyle(Color.textSecondary)
                        .accessibilityLabel(voiceOver("auth.reset.instructions", "해당 메일로 비밀번호 재설정 메일을 보내드릴게요."))
                }

                // placeholder가 예시 주소라 그대로 읽으면 무슨 칸인지 알 수 없다
                AuthTextField(placeholder: "example@ex.com", text: $viewModel.email, fieldName: voiceOver("auth.field.email", "이메일 주소"))
                    .keyboardType(.emailAddress)
                    .textContentType(.username)
            }
        }
        .alert("이메일 전송 완료", isPresented: $viewModel.isSent) {
            Button("확인") { dismiss() } // 로그인 화면으로 돌아가기
        } message: {
            Text("이메일로 전송된 링크를 통해 비밀번호를 재설정해 주세요.")
        }
        .alert(
            "전송 실패",
            isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.errorMessage = nil } }
            )
        ) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }
}

#Preview {
    NavigationStack {
        PasswordResetView(viewModel: PasswordResetViewModel(authService: MockAuthService(isSignedIn: false)))
    }
}
