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
        .analyticsScreen(.login)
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

    // MARK: - 입력창 + 로그인 유지

    private var inputSection: some View {
        @Bindable var viewModel = viewModel
        return VStack(alignment: .trailing, spacing: 12) {
            AuthTextField(placeholder: "이메일 주소", text: $viewModel.email)
                .keyboardType(.emailAddress)
                .textContentType(.username)

            AuthTextField(placeholder: "비밀번호", text: $viewModel.password, isSecure: true)
                .textContentType(.password)
                .onSubmit { Task { await signIn() } }

            Button {
                viewModel.keepSignedIn.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(viewModel.keepSignedIn ? "check-square" : "square")
                        .renderingMode(.template)
                        .resizable()
                        .frame(width: 20, height: 20)
                    Text("로그인 유지")
                        .font(Font.Pretendard.caption)
                }
                .foregroundStyle(viewModel.keepSignedIn ? Color.textAccent : Color.textSecondary)
            }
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
            NavigationLink("회원가입") {
                SignUpView(viewModel: SignUpViewModel(authService: session.services.auth))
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

#Preview {
    let services = AppServices.makeMock(isSignedIn: false)
    NavigationStack {
        LoginView(viewModel: LoginViewModel(authService: services.auth))
    }
    .environment(SessionStore(services: services))
}
