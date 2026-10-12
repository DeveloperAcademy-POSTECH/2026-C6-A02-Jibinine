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
                AuthTextField(placeholder: "닉네임 (최대 5자)", text: $viewModel.nickname)
                    .textContentType(.name)
            }

            readingStyleSection
                .padding(.top, 18) // 섹션 간격 50 (기본 간격 32 + 18)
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

    // MARK: - 독서 스타일

    private var readingStyleSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("독서 스타일을 선택해 주세요.")
                    .font(Font.Pretendard.title2)
                    .foregroundStyle(Color.textPrimary)
                Text("나중에 설정에서 변경할 수 있어요.")
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textSecondary)
            }

            HStack(spacing: 16) {
                ForEach(ReadingSpeed.allCases, id: \.self) { speed in
                    ReadingStyleCard(speed: speed, isSelected: viewModel.selectedSpeed == speed) {
                        viewModel.selectedSpeed = speed
                    }
                }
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

#Preview {
    let services = AppServices.makeMock(isSignedIn: true)
    NavigationStack {
        ProfileSetupView(viewModel: ProfileSetupViewModel(userId: "new-user", userService: services.user))
    }
    .environment(SessionStore(services: services))
}
