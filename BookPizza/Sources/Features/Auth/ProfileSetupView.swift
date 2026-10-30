//
//  ProfileSetupView.swift
//  BookPizza
//
//  Created by kosoobin on 10/13/26.
//

import SwiftUI

/// 프로필 설정 화면 (회원가입 마지막 단계: 닉네임 + 독서 스타일)
struct ProfileSetupView: View {
    @Environment(SessionStore.self) private var session
    @State private var viewModel: ProfileSetupViewModel

    init(viewModel: ProfileSetupViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        @Bindable var viewModel = viewModel

        AuthFormScaffold(
            title: "환영합니다!",
            headerImage: "pizza-happy",
            buttonTitle: "회원가입 완료",
            isButtonEnabled: viewModel.canComplete,
            isLoading: viewModel.isLoading
        ) {
            Task { await complete() }
        } content: {
            AuthFieldSection(title: "닉네임을 입력해 주세요.") {
                AuthTextField(
                    placeholder: "닉네임 (최대 \(ProfileSetupViewModel.nicknameMaxLength)자)",
                    text: $viewModel.nickname,
                    maxLength: ProfileSetupViewModel.nicknameMaxLength
                )
                .textContentType(.name)
            }

            TermsAgreementView(isAgreed: $viewModel.isTermsAgreed)
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                // 뒤로가기 = 로그아웃 후 로그인 화면으로
                Button {
                    Task { await session.signOut() }
                } label: {
                    Image(systemName: "chevron.left")
                }
                .accessibilityLabel("로그인 화면으로 돌아가기")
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

    // MARK: - Private

    private func complete() async {
        if await viewModel.complete() {
            await session.refresh() // → signedIn → 메인 탭
        }
    }
}

#Preview {
    let services = AppServices.makeMock(isSignedIn: true)
    NavigationStack {
        ProfileSetupView(viewModel: ProfileSetupViewModel(userId: "new-user", userService: services.user))
    }
    .environment(SessionStore(services: services))
}
