//
//  ProfileSetupView.swift
//  BookPizza
//
//  Created by kosoobin on 10/13/26.
//

import SwiftUI

/// 프로필 설정 화면 (회원가입 마지막 단계: 닉네임)
/// - 이 기기에 가입 동의 기록이 없으면 닉네임 입력 전에 가입 안내·동의 화면을 먼저 보여준다
struct ProfileSetupView: View {
    @Environment(SessionStore.self) private var session
    @Environment(\.voiceOverLocalization) private var voiceOver
    @State private var viewModel: ProfileSetupViewModel

    init(viewModel: ProfileSetupViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        Group {
            if viewModel.hasAgreedToTerms {
                profileForm
            } else {
                // 이 기기에 동의 기록이 없으면(앱 재설치, 다른 기기에서 인증 완료 등) 닉네임 전에 동의부터 받는다
                SignUpConsentView {
                    viewModel.agreeToTerms()
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                // 뒤로가기 = 로그아웃 후 로그인 화면으로
                Button {
                    Task { await session.signOut() }
                } label: {
                    Image(systemName: "chevron.left")
                }
                .accessibilityLabel(voiceOver("auth.profile.back", "로그인 화면으로 돌아가기"))
                .accessibilityHint(voiceOver("auth.profile.backHint", "로그아웃돼요. 다시 로그인하면 닉네임 설정부터 이어서 해요"))
            }
        }
        .alert(
            "저장 실패",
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

    // MARK: - 닉네임 입력

    private var profileForm: some View {
        @Bindable var viewModel = viewModel

        return AuthFormScaffold(
            title: "환영합니다!",
            headerImage: "reto-illust-logo",
            buttonTitle: "회원가입 완료",
            spokenTitle: voiceOver("auth.profile.welcome", "환영합니다!"),
            spokenButtonTitle: voiceOver("auth.profile.complete", "회원가입 완료"),
            isButtonEnabled: viewModel.canComplete,
            isLoading: viewModel.isLoading,
            buttonHint: voiceOver("auth.profile.nicknameRequired", "닉네임을 입력하면 누를 수 있어요")
        ) {
            Task { await complete() }
        } content: {
            AuthFieldSection(title: "닉네임을 입력해 주세요.", spokenTitle: voiceOver("auth.profile.nicknamePrompt", "닉네임을 입력해 주세요.")) {
                AuthTextField(
                    placeholder: "닉네임 (최대 \(ProfileSetupViewModel.nicknameMaxLength)자)",
                    text: $viewModel.nickname,
                    maxLength: ProfileSetupViewModel.nicknameMaxLength,
                    fieldName: voiceOver("auth.field.nickname", "닉네임"),
                    fieldHint: voiceOver("auth.field.nicknameLimit", "최대 \(ProfileSetupViewModel.nicknameMaxLength)자")
                )
                .textContentType(.name)
            }
        }
    }

    // MARK: - Private

    private func complete() async {
        if await viewModel.complete() {
            await session.refresh() // → signedIn → 메인 탭
        }
    }
}

#Preview("회원가입 · 닉네임 입력") {
    let services = AppServices.makeMock(isSignedIn: true)
    NavigationStack {
        ProfileSetupView(viewModel: ProfileSetupViewModel(
            userId: "new-user",
            userService: services.user,
            hasAgreedToTerms: true
        ))
    }
    .environment(SessionStore(services: services))
}
