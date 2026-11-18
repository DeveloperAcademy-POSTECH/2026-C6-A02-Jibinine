//
//  LoginView.swift
//  BookPizza
//
//  Created by kosoobin on 10/12/26.
//

import SwiftUI

/// 로그인 화면
struct LoginView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(SessionStore.self) private var session
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var viewModel: LoginViewModel
    /// Apple 로고 크기: 기본 18, 버튼 글자(headline)와 같은 비율로 커진다
    @ScaledMetric(relativeTo: .headline) private var appleLogoSize: CGFloat = 18

    private var logoScale: CGFloat { windowLayout.usesCompactLayout ? 2.0 / 3.0 : 1 }

    init(viewModel: LoginViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                
                    Image("reto-illust-logo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 70 * logoScale, height: 70 * logoScale)
                        .padding(.bottom, 12 * logoScale)
                        .accessibilityHidden(true)
                
                    // 글자 로고를 화면 제목으로 읽는다 (에셋 이름 대신 앱 이름 + 화면 이름)
                    Image("reto-typo-logo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 120 * logoScale)
                        .padding(.bottom, 40)
                        .accessibilityLabel(voiceOver("auth.login.title", "RETO 로그인"))
                        .accessibilityRemoveTraits(.isImage)
                        .accessibilityAddTraits(.isHeader)

                    inputSection
                        .padding(.bottom, 20)

                    Button("로그인") {
                        Task { await signIn() }
                    }
                    .buttonStyle(.primary)
                    .disabled(!viewModel.canSignIn)
                    .accessibilityLabel(viewModel.isLoading
                        ? voiceOver("auth.login.loading", "로그인 중")
                        : voiceOver("auth.login.submit", "로그인"))
                    // 흐리게 표시된 이유를 알려준다 (입력 전에는 누를 수 없음)
                    .accessibilityHint(viewModel.canSignIn || viewModel.isLoading ? "" : voiceOver("auth.login.requirements", "이메일 주소와 비밀번호를 입력하면 누를 수 있어요"))

                    divider
                        .padding(.vertical, 40)

                    appleButton

                    linkButtons
                        .padding(.top, 32)
                }
                .padding(.horizontal, windowLayout.horizontalPadding)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .frame(minHeight: geometry.size.height) // 여유가 있으면 중앙 정렬, 부족하면 스크롤
            }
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
            AuthTextField(placeholder: String(localized: "이메일 주소"), text: $viewModel.email, fieldName: voiceOver("auth.field.email", "이메일 주소"))
                .keyboardType(.emailAddress)
                .textContentType(.username)

            AuthTextField(placeholder: String(localized: "비밀번호"), text: $viewModel.password, isSecure: true, fieldName: voiceOver("auth.field.password", "비밀번호"))
                .textContentType(.password)
                .onSubmit { Task { await signIn() } }
        }
    }

    // MARK: - 또는

    private var divider: some View {
        HStack(spacing: 16) {
            line(isLeading: true)
            Text("또는")
                .font(Font.Pretendard.caption)
                .foregroundStyle(Color.textTertiary)
                .accessibilityLabel(voiceOver("auth.login.or", "또는"))
            line(isLeading: false)
        }
    }

    private func line(isLeading: Bool) -> some View {
        Rectangle()
            .fill(
                LinearGradient(
                    colors: [Color.borderSubtle, Color.surfaceCanvas],
                    startPoint: isLeading ? .trailing : .leading,
                    endPoint: isLeading ? .leading : .trailing
                )
            )
            .frame(height: 1)
    }

    // MARK: - Apple 로그인

    private var appleButton: some View {
        Button {
            // 로그인 전에는 이미 가입한 계정인지 알 수 없어서, 동의를 묻지 않고 바로 Apple 인증을 한다
            // - 이미 가입한 계정: 그대로 로그인 (기기 동의 기록과 상관없이. 재설치·다른 기기여도 동의 화면이 다시 뜨지 않게)
            // - 새 계정: 로그인 후 프로필 설정(ProfileSetupView)에서 약관 동의 → 닉네임 순서로 진행
            Task { await signInWithApple() }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "apple.logo")
                    .font(.system(size: appleLogoSize))
                    .accessibilityHidden(true)
                Text("Apple로 계속하기")
                    .font(Font.Pretendard.headline)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
            // 공통 버튼(.primary)과 같은 크기 규칙: 기본 높이 52, 글자가 커지면 늘어남
            .padding(.horizontal, ButtonLayout.horizontalPadding)
            .padding(.vertical, ButtonLayout.verticalPadding)
            .frame(maxWidth: .infinity, minHeight: ButtonLayout.minHeight)
            .background(
                colorScheme == .dark ? Color.white : Color.black,
                in: RoundedRectangle(cornerRadius: 16)
            )
        }
        .disabled(viewModel.isLoading)
        .accessibilityLabel(voiceOver("auth.login.apple", "Apple로 계속하기"))
        .accessibilityHint(voiceOver("auth.login.appleHint", "Apple 계정으로 로그인해요. 처음이면 로그인한 뒤 약관 동의와 닉네임 설정을 진행해요"))
    }

    // MARK: - 회원가입 / 비밀번호 찾기

    private var linkButtons: some View {
        // 접근성 글자 크기에서는 두 링크가 한 줄에 안 들어가서 위아래로 쌓는다
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 20))
            : AnyLayout(HStackLayout(spacing: 40))

        return layout {
            // 가입 안내·동의 → 이메일·비밀번호 입력 → 이메일 인증 → 닉네임
            NavigationLink("회원가입") {
                EmailSignUpConsentStep(authService: session.services.auth)
            }
            .accessibilityLabel(voiceOver("auth.signup.title", "회원가입"))
            .accessibilityHint(voiceOver("auth.login.signupHint", "이메일로 가입해요. 약관 동의, 이메일 인증, 닉네임 설정 순서로 진행해요"))
            NavigationLink("비밀번호 찾기") {
                PasswordResetView(viewModel: PasswordResetViewModel(authService: session.services.auth))
            }
            .accessibilityLabel(voiceOver("auth.reset.title", "비밀번호 찾기"))
            .accessibilityHint(voiceOver("auth.login.resetHint", "가입한 이메일로 비밀번호 재설정 메일을 받아요"))
        }
        .font(Font.Pretendard.caption)
        .foregroundStyle(Color.textPrimary)
    }

    // MARK: - Private

    private func signIn() async {
        await PerformanceSignpost.$loadingContext.withValue("email-login request=\(UUID().uuidString)") {
            await PerformanceSignpost.measureLoading("EmailLoginFlow") {
                if await viewModel.signIn() {
                    await session.refresh()
                }
            }
        }
    }

    private func signInWithApple() async {
        await PerformanceSignpost.$loadingContext.withValue("apple-login request=\(UUID().uuidString)") {
            await PerformanceSignpost.measureLoading("AppleLoginFlow") {
                if await viewModel.signInWithApple() {
                    await session.refresh() // 첫 로그인 → 프로필 설정, 기존 사용자 → 메인 탭
                }
            }
        }
    }
}

// MARK: - 이메일 가입 첫 단계

/// 이메일 회원가입의 첫 단계: 가입 안내·동의 화면 → "동의하고 계속" → 이메일·비밀번호 입력
/// - 동의 화면은 Apple로 새로 가입할 때(프로필 설정 전)도 쓰기 때문에, 다음 단계로 넘어가는 처리는 여기서 따로 붙인다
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

#Preview("더 큰 텍스트 AX5") {
    let services = AppServices.makeMock(isSignedIn: false)
    NavigationStack {
        LoginView(viewModel: LoginViewModel(authService: services.auth))
    }
    .environment(SessionStore(services: services))
    .dynamicTypeSize(.accessibility5)
}
