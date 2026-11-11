//
//  EmailVerificationView.swift
//  BookPizza
//
//  Created by kosoobin on 10/12/26.
//

import SwiftUI

/// 이메일 인증 대기 화면
/// - 가운데: 안내 일러스트 + 문구
/// - 하단: 인증 완료(메인) / 메일 재전송(보조) 버튼
struct EmailVerificationView: View {
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(SessionStore.self) private var session
    @Environment(\.scenePhase) private var scenePhase
    @State private var viewModel: EmailVerificationViewModel

    init(viewModel: EmailVerificationViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("회원가입")
                        .font(Font.Pretendard.display)
                        .foregroundStyle(Color.textPrimary)
                        // 회원가입 화면과 제목이 같아서, 지금 단계를 함께 읽는다
                        .accessibilityLabel(voiceOver("auth.verify.title", "회원가입, 이메일 인증"))
                        .accessibilityAddTraits(.isHeader)

                    Spacer(minLength: 24)
                    guideSection
                        .frame(maxWidth: .infinity)
                    Spacer(minLength: 24)
                }
                .padding(.horizontal, windowLayout.horizontalPadding)
                .padding(.top, windowLayout.contentTopPadding(iPad: 24))
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .frame(minHeight: geometry.size.height)
            }
        }
        .background(Color.surfaceCanvas)
        .safeAreaInset(edge: .bottom) {
            bottomButtons
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                // 뒤로가기 = 방금 만든(인증 안 된) 계정을 지우고 로그인 화면으로
                Button {
                    Task {
                        await viewModel.discardAccount()
                        await session.refresh() // → signedOut → 로그인 화면
                    }
                } label: {
                    Image(systemName: "chevron.left")
                }
                .accessibilityLabel(voiceOver("auth.verify.cancel", "회원가입 취소"))
                .accessibilityHint(voiceOver("auth.verify.cancelHint", "방금 만든 계정을 지우고 로그인 화면으로 돌아가요"))
            }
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

    // MARK: - 안내 (일러스트 + 문구)

    private var guideSection: some View {
        VStack(spacing: 20) {
            Image("mail-pizza")
                .resizable()
                .scaledToFit()
                .frame(width: 130, height: 116)
                .accessibilityHidden(true)

            VStack(spacing: 8) {
                Text("인증 이메일 전송 완료!")
                    .font(Font.Pretendard.title)
                    .foregroundStyle(Color.textPrimary)
                    .accessibilityLabel(voiceOver("auth.verify.sent", "인증 이메일 전송 완료!"))
                Text("메일함의 링크를 눌러 이메일 인증을 완료해 주세요.")
                    .font(Font.Pretendard.body)
                    .foregroundStyle(Color.textSecondary)
                    .accessibilityLabel(voiceOver("auth.verify.instructions", "메일함의 링크를 눌러 이메일 인증을 완료해 주세요."))
            }
            .multilineTextAlignment(.center)
            // 안내 두 줄을 한 번에 읽는다
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: - 하단 버튼

    private var bottomButtons: some View {
        VStack(spacing: 12) {
            Button {
                Task { await check(showsMessage: true) }
            } label: {
                if viewModel.isChecking {
                    ProgressView()
                        .tint(Color.textOnAccent)
                } else {
                    Text("인증 완료")
                }
            }
            .buttonStyle(.primary)
            .disabled(viewModel.isChecking)
            .accessibilityLabel(viewModel.isChecking
                ? voiceOver("auth.verify.checking", "인증 확인 중")
                : voiceOver("auth.verify.confirm", "인증 완료"))
            .accessibilityHint(voiceOver("auth.verify.confirmHint", "메일의 링크를 누른 뒤 눌러 주세요. 메일 앱에서 돌아오면 자동으로 확인해요"))

            Button(
                viewModel.resendCooldown > 0
                    ? "메일 재전송 (\(viewModel.resendCooldown)초)"
                    : "메일 재전송"
            ) {
                Task { await viewModel.resendMail() }
            }
            .buttonStyle(.secondary)
            .disabled(viewModel.resendCooldown > 0)
            // 괄호 속 숫자 대신 언제 다시 보낼 수 있는지 말로 읽는다
            .accessibilityLabel(
                viewModel.resendCooldown > 0
                    ? voiceOver("auth.verify.resendCountdown", "메일 재전송, \(viewModel.resendCooldown)초 후에 다시 보낼 수 있어요")
                    : voiceOver("auth.verify.resend", "메일 재전송")
            )
        }
        .padding(.horizontal, windowLayout.horizontalPadding)
        .padding(.bottom, 12)
        .background(Color.surfaceCanvas)
    }

    // MARK: - Private

    private func check(showsMessage: Bool) async {
        if await viewModel.checkVerification(showsMessage: showsMessage) {
            await session.refresh() // → needsProfile → 프로필 설정 화면
        }
    }
}

#Preview {
    let services = AppServices.mock
    NavigationStack {
        EmailVerificationView(
            viewModel: EmailVerificationViewModel(authService: services.auth)
        )
    }
    .environment(SessionStore(services: services))
}
