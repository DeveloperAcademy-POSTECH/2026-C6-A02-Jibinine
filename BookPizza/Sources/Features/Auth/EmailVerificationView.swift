//
//  EmailVerificationView.swift
//  BookPizza
//
//  Created by kosoobin on 10/12/26.
//

import SwiftUI

/// 이메일 인증 대기 화면
/// TODO: 디자이너 하이파이 나오면 레이아웃 교체 (지금은 임시 디자인)
struct EmailVerificationView: View {
    @Environment(SessionStore.self) private var session
    @Environment(\.scenePhase) private var scenePhase
    @State private var viewModel: EmailVerificationViewModel

    init(viewModel: EmailVerificationViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        AuthFormScaffold(
            title: "이메일 인증",
            buttonTitle: "인증 완료",
            isLoading: viewModel.isChecking
        ) {
            Task { await check(showsMessage: true) }
        } content: {
            VStack(alignment: .leading, spacing: 8) {
                Text("\(viewModel.email)로 인증 메일을 보냈어요.")
                    .font(Font.Pretendard.title2)
                    .foregroundStyle(Color.textPrimary)
                Text("메일함에서 인증 링크를 누른 뒤 '인증 완료'를 눌러 주세요.\n메일이 보이지 않으면 스팸함도 확인해 주세요.")
                    .font(Font.Pretendard.body)
                    .foregroundStyle(Color.textSecondary)
            }

            VStack(alignment: .leading, spacing: 16) {
                Button {
                    Task { await viewModel.resendMail() }
                } label: {
                    Text(viewModel.resendCooldown > 0
                         ? "인증 메일 다시 보내기 (\(viewModel.resendCooldown)초)"
                         : "인증 메일 다시 보내기")
                }
                .disabled(viewModel.resendCooldown > 0)
                .foregroundStyle(viewModel.resendCooldown > 0 ? Color.textTertiary : Color.textAccent)

                Button("다른 이메일로 가입하기") {
                    Task {
                        await viewModel.discardAccount()
                        await session.refresh() // → signedOut → 로그인 화면
                    }
                }
                .foregroundStyle(Color.textSecondary)
            }
            .font(Font.Pretendard.headline)
        }
        .onAppear {
            viewModel.startCooldown()
        }
        // 메일 앱에서 링크를 누르고 돌아오면 자동으로 확인
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task { await check(showsMessage: false) }
            }
        }
        .alert(
            "이메일 인증",
            isPresented: Binding(
                get: { viewModel.alertMessage != nil },
                set: { if !$0 { viewModel.alertMessage = nil } }
            )
        ) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(viewModel.alertMessage ?? "")
        }
    }

    private func check(showsMessage: Bool) async {
        if await viewModel.checkVerification(showsMessage: showsMessage) {
            await session.refresh() // → needsProfile → 프로필 설정 화면
        }
    }
}

#Preview {
    let services = AppServices.mock
    EmailVerificationView(
        viewModel: EmailVerificationViewModel(email: "test@bookpizza.com", authService: services.auth)
    )
    .environment(SessionStore(services: services))
}
