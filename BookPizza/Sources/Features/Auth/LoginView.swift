//
//  LoginView.swift
//  BookPizza
//
//  Created by kosoobin on 10/12/26.
//

import SwiftUI

/// 로그인 화면
struct LoginView: View {
    @Environment(SessionStore.self) private var session
    @State private var viewModel: LoginViewModel

    init(viewModel: LoginViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Image("dough")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 64, height: 80)
                    .padding(.bottom, 40)

                inputSection
                    .padding(.bottom, 20)

                Button("로그인") {
                    Task { await signIn() }
                }
                .buttonStyle(.primary)
                .disabled(!viewModel.canSignIn)

                divider
                    .padding(.vertical, 40)

                appleButton

                linkButtons
                    .padding(.top, 32)
            }
            .padding(.horizontal, 32)
            .frame(maxWidth: .infinity)
            .containerRelativeFrame(.vertical) // 화면 세로 가운데 정렬
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color.surfaceCanvas)
        .alert(
            "로그인 실패",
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

    // MARK: - 입력창

    private var inputSection: some View {
        @Bindable var viewModel = viewModel
        return VStack(spacing: 12) {
            AuthTextField(placeholder: "이메일 주소", text: $viewModel.email)
                .keyboardType(.emailAddress)
                .textContentType(.username)

            AuthTextField(placeholder: "비밀번호", text: $viewModel.password, isSecure: true)
                .textContentType(.password)
                .onSubmit { Task { await signIn() } }
        }
    }

    // MARK: - 또는

    private var divider: some View {
        HStack(spacing: 16) {
            line
            Text("또는")
                .font(Font.Pretendard.caption)
                .foregroundStyle(Color.textTertiary)
            line
        }
    }

    private var line: some View {
        Rectangle()
            .fill(Color.borderSubtle)
            .frame(height: 1)
    }

    // MARK: - Apple 로그인

    private var appleButton: some View {
        Button {
            Task { await signInWithApple() }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "apple.logo")
                    .font(.system(size: 18))
                Text("Apple로 계속하기")
                    .font(Font.Pretendard.headline)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(.black, in: RoundedRectangle(cornerRadius: 16))
        }
        .disabled(viewModel.isLoading)
    }

    // MARK: - 회원가입 / 비밀번호 찾기

    private var linkButtons: some View {
        HStack(spacing: 40) {
            // 가입 안내·동의 → 이메일·비밀번호 입력 → 이메일 인증 → 닉네임
            NavigationLink("회원가입") {
                EmailSignUpConsentStep(authService: session.services.auth)
            }
            NavigationLink("비밀번호 찾기") {
                PasswordResetView(viewModel: PasswordResetViewModel(authService: session.services.auth))
            }
        }
        .font(Font.Pretendard.caption)
        .foregroundStyle(Color.textPrimary)
    }

    // MARK: - Private

    private func signIn() async {
        if await viewModel.signIn() {
            await session.refresh()
        }
    }

    private func signInWithApple() async {
        if await viewModel.signInWithApple() {
            await session.refresh() // 첫 로그인 → 프로필 설정, 기존 사용자 → 메인 탭
        }
    }
}

// MARK: - 이메일 가입 첫 단계

/// 이메일 회원가입의 첫 단계: 가입 안내·동의 화면 → "동의하고 계속" → 이메일·비밀번호 입력
/// - 동의 화면은 Apple 로그인에서도 쓰기 때문에, 다음 단계로 넘어가는 처리는 여기서 따로 붙인다
private struct EmailSignUpConsentStep: View {
    let authService: any AuthService
    /// 동의 후 이메일·비밀번호 입력 화면으로 이동
    @State private var showsSignUpForm = false

    var body: some View {
        SignUpConsentView {
            SignUpConsentStore.recordAgreement()
            showsSignUpForm = true
        }
        .navigationDestination(isPresented: $showsSignUpForm) {
            SignUpView(viewModel: SignUpViewModel(authService: authService))
        }
    }
}

#Preview {
    let services = AppServices.makeMock(isSignedIn: false)
    NavigationStack {
        LoginView(viewModel: LoginViewModel(authService: services.auth))
    }
    .environment(SessionStore(services: services))
}
