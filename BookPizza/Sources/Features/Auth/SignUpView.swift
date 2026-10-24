//
//  SignUpView.swift
//  BookPizza
//
//  Created by kosoobin on 10/12/26.
//

import SwiftUI

/// 회원가입 화면 (이메일 + 비밀번호 → 다음 → 이메일 인증 화면)
struct SignUpView: View {
    @Environment(SessionStore.self) private var session
    @State private var viewModel: SignUpViewModel

    init(viewModel: SignUpViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        @Bindable var viewModel = viewModel

        AuthFormScaffold(
            title: "회원가입",
            buttonTitle: "다음",
            isButtonEnabled: viewModel.canSignUp,
            isLoading: viewModel.isLoading
        ) {
            Task { await signUp() }
        } content: {
            AuthFieldSection(title: "이메일 주소", errorMessage: viewModel.emailError) {
                AuthTextField(placeholder: "example@ex.com", text: $viewModel.email)
                    .keyboardType(.emailAddress)
                    .textContentType(.username)
            }

            AuthFieldSection(title: "비밀번호", errorMessage: viewModel.passwordError) {
                AuthTextField(placeholder: "영문, 숫자 포함 8자 이상", text: $viewModel.password, isSecure: true)
                    .textContentType(.newPassword)
                AuthTextField(placeholder: "비밀번호 재입력", text: $viewModel.passwordConfirm, isSecure: true)
                    .textContentType(.newPassword)
            }
        }
        .analyticsScreen(.signUp)
        .alert(
            "회원가입 실패",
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

    private func signUp() async {
        if await viewModel.signUp() {
            await session.refresh() // → needsEmailVerification → 이메일 인증 화면
        }
    }
}

#Preview {
    let services = AppServices.makeMock(isSignedIn: false)
    NavigationStack {
        SignUpView(viewModel: SignUpViewModel(authService: services.auth))
    }
    .environment(SessionStore(services: services))
}
