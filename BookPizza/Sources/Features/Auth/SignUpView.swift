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
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var viewModel: SignUpViewModel

    init(viewModel: SignUpViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        @Bindable var viewModel = viewModel

        AuthFormScaffold(
            title: String(localized: "회원가입"),
            buttonTitle: String(localized: "다음"),
            spokenTitle: voiceOver("auth.signup.title", "회원가입"),
            spokenButtonTitle: voiceOver("creation.next", "다음"),
            isButtonEnabled: viewModel.canSignUp,
            isLoading: viewModel.isLoading,
            // 흐리게 표시된 이유: 오류가 있으면 그 문구, 없으면 남은 입력을 알려준다
            buttonHint: emailErrorAnnouncement ?? passwordErrorAnnouncement ?? passwordConfirmErrorAnnouncement ?? voiceOver("auth.signup.requirements", "이메일 주소와 비밀번호를 모두 입력해 주세요")
        ) {
            Task { await signUp() }
        } content: {
            // 안내 문구가 생기거나 사라지면 아래 칸이 부드럽게 밀리도록 묶어서 애니메이션을 준다
            VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
                // 소제목과 입력칸 이름이 같아서 소제목은 VoiceOver에서 건너뛰고, 입력칸에서 이름을 읽는다
                AuthFieldSection(
                    title: String(localized: "이메일 주소"),
                    errorMessage: viewModel.emailError,
                    spokenError: emailErrorAnnouncement,
                    readsTitle: false
                ) {
                    AuthTextField(placeholder: "example@ex.com", text: $viewModel.email, fieldName: voiceOver("auth.field.email", "이메일 주소"), isInvalid: viewModel.emailError != nil)
                        .keyboardType(.emailAddress)
                        .textContentType(.username)
                }

                // 비밀번호와 재입력 칸은 안내 문구를 칸마다 따로 보여 주고, 두 칸 사이를 넓혀 어느 칸의 안내인지 구분한다
                AuthFieldSection(title: String(localized: "비밀번호"), readsTitle: false) {
                    VStack(alignment: .leading, spacing: Layout.passwordFieldSpacing) {
                        VStack(alignment: .leading, spacing: Layout.errorSpacing) {
                            AuthTextField(
                                placeholder: String(localized: "영문, 숫자 포함 8자 이상"),
                                text: $viewModel.password,
                                isSecure: true,
                                fieldName: voiceOver("auth.field.password", "비밀번호"),
                                fieldHint: voiceOver("auth.field.passwordHint", "영문, 숫자 포함 8자 이상"),
                                isInvalid: viewModel.passwordError != nil
                            )
                            .textContentType(.newPassword)

                            if let message = viewModel.passwordError {
                                InputErrorMessage(text: message, accessibilityText: passwordErrorAnnouncement)
                                    .transition(.opacity)
                            }
                        }

                        VStack(alignment: .leading, spacing: Layout.errorSpacing) {
                            AuthTextField(
                                placeholder: String(localized: "비밀번호 재입력"),
                                text: $viewModel.passwordConfirm,
                                isSecure: true,
                                fieldName: voiceOver("auth.field.confirmPassword", "비밀번호 재입력"),
                                isInvalid: viewModel.passwordConfirmError != nil
                            )
                            .textContentType(.newPassword)

                            if let message = viewModel.passwordConfirmError {
                                InputErrorMessage(text: message, accessibilityText: passwordConfirmErrorAnnouncement)
                                    .transition(.opacity)
                            }
                        }
                    }
                }
            }
            .animation(reduceMotion ? nil : InputErrorMessage.appearanceAnimation, value: errorState)
        }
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

    /// 칸별 안내 문구가 바뀔 때만 애니메이션을 주기 위한 값
    private var errorState: [String?] {
        [viewModel.emailError, viewModel.passwordError, viewModel.passwordConfirmError]
    }

    private var emailErrorAnnouncement: String? {
        guard viewModel.emailError != nil else { return nil }
        return voiceOver("auth.signup.emailInvalid", "이메일 형식이 올바르지 않아요.")
    }

    private var passwordErrorAnnouncement: String? {
        guard viewModel.passwordError != nil else { return nil }
        return voiceOver("auth.signup.passwordInvalid", "영문, 숫자를 포함해 8자 이상 입력해 주세요.")
    }

    private var passwordConfirmErrorAnnouncement: String? {
        guard viewModel.passwordConfirmError != nil else { return nil }
        return voiceOver("auth.signup.passwordMismatch", "입력하신 비밀번호와 일치하지 않아요.")
    }

    private func signUp() async {
        if await viewModel.signUp() {
            await session.refresh() // → needsEmailVerification → 이메일 인증 화면
        }
    }
}

private enum Layout {
    /// AuthFormScaffold의 내용 간격과 같게 (묶음 VStack을 하나 더 두어도 배치가 그대로이도록)
    static let sectionSpacing: CGFloat = 32
    /// 비밀번호 칸과 재입력 칸 사이 (각 칸의 안내 문구가 어느 칸 것인지 구분되도록 넓게)
    static let passwordFieldSpacing: CGFloat = 24
    /// 입력칸과 그 아래 안내 문구 사이 (AuthFieldSection과 같은 간격)
    static let errorSpacing: CGFloat = 12
}

#Preview {
    let services = AppServices.makeMock(isSignedIn: false)
    NavigationStack {
        SignUpView(viewModel: SignUpViewModel(authService: services.auth))
    }
    .environment(SessionStore(services: services))
}
