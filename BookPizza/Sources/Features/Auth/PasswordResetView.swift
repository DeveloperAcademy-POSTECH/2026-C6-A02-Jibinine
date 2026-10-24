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
    @State private var viewModel: PasswordResetViewModel

    init(viewModel: PasswordResetViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        @Bindable var viewModel = viewModel

        AuthFormScaffold(
            title: "비밀번호 찾기",
            buttonTitle: "전송하기",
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
                    Text("해당 메일로 비밀번호 재설정 메일을 보내드릴게요.")
                        .font(Font.Pretendard.caption2)
                        .foregroundStyle(Color.textSecondary)
                }

                AuthTextField(placeholder: "example@ex.com", text: $viewModel.email)
                    .keyboardType(.emailAddress)
                    .textContentType(.username)
            }
        }
        .analyticsScreen(.passwordReset)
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
