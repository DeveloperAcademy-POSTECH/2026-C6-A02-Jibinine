//
//  AccountDeletionView.swift
//  BookPizza
//
//  Created by kosoobin on 10/19/26.
//

import SwiftUI

/// 탈퇴하기 전 확인 화면 (설정 → 탈퇴하기)
/// - 탈퇴 정책을 보여주고, "상기 내용을 확인했습니다." → 확인 알럿 → 본인 확인 → 탈퇴
/// - 설정 화면과 같은 SettingsViewModel을 넘겨받아 사용 (탈퇴 로직은 그대로 재사용)
struct AccountDeletionView: View {
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(SessionStore.self) private var session
    let viewModel: SettingsViewModel

    var body: some View {
        @Bindable var viewModel = viewModel

        VStack(alignment: .leading, spacing: Layout.titleSpacing) {
            Text("탈퇴하기 전 확인해 주세요.")
                .font(Font.Pretendard.display)
                .tracking(Layout.displayTracking)
                .foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityLabel(voiceOver("profile.delete.title", "탈퇴하기 전 확인해 주세요."))

            PolicyDocumentBox(document: .accountDeletion)
                .padding(.bottom, Layout.boxBottomPadding)
        }
        .padding(.horizontal, windowLayout.horizontalPadding)
        .padding(.top, windowLayout.contentTopPadding(iPad: 24))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.surfaceCanvas)
        // 뒤로가기를 본문 좌우 여백에 맞춘 상단 줄
        .navigationHeader()
        .safeAreaInset(edge: .bottom) {
            Button("상기 내용을 확인했습니다.") {
                viewModel.requestDeletion()
            }
            .buttonStyle(.primary)
            .accessibilityLabel(voiceOver("profile.delete.read", "상기 내용을 확인했습니다."))
            // 이 버튼이 바로 탈퇴는 아니라는 걸 알려준다 (확인창 → 본인 확인 → 탈퇴)
            .accessibilityHint(voiceOver("profile.delete.confirmHint", "누르면 탈퇴를 한 번 더 확인해요"))
            .padding(.horizontal, windowLayout.horizontalPadding)
            .padding(.vertical, Layout.bottomButtonPadding)
            .background(Color.surfaceCanvas)
        }
        .disabled(viewModel.isProcessing)
        .overlay {
            if viewModel.isProcessing {
                Color.clear
                    .frame(width: 112, height: 112)
                    .allowsHitTesting(false)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(voiceOver("profile.delete.processing", "탈퇴 처리 중"))
            }
        }
        // 탈퇴 확인 (Apple 계정): 확인 후 Apple 로그인으로 본인 확인
        .alert(voiceOver("alert.deleteAccount.title", "정말 탈퇴하시겠습니까?"), isPresented: $viewModel.isConfirmingAppleDeletion) {
            Button(voiceOver("alert.cancel", "취소"), role: .cancel) {}
            Button(voiceOver("profile.settings.delete", "탈퇴하기"), role: .destructive) {
                Task { await deleteAccount { await viewModel.deleteWithApple() } }
            }
        } message: {
            Text(voiceOver("alert.deleteAccount.message.apple", "이 작업은 취소할 수 없어요.\n본인 확인을 위해 Apple 로그인을 한 번 더 진행해요."))
        }
        // 탈퇴 확인 + 비밀번호 입력 (이메일 계정)
        .alert(voiceOver("alert.deleteAccount.title", "정말 탈퇴하시겠습니까?"), isPresented: $viewModel.isAskingPassword) {
            SecureField(voiceOver("alert.deleteAccount.passwordField", "비밀번호"), text: $viewModel.password)
            Button(voiceOver("alert.cancel", "취소"), role: .cancel) {
                viewModel.password = ""
            }
            Button(voiceOver("profile.settings.delete", "탈퇴하기"), role: .destructive) {
                Task { await deleteAccount { await viewModel.deleteWithPassword() } }
            }
        } message: {
            Text(voiceOver("alert.deleteAccount.message.password", "이 작업은 취소할 수 없어요.\n본인 확인을 위해 비밀번호를 입력해 주세요."))
        }
        // 탈퇴 실패 안내
        .alert(
            voiceOver("alert.deleteAccount.failed", "탈퇴 실패"),
            isPresented: Binding(
                get: { viewModel.deletionErrorMessage != nil },
                set: { if !$0 { viewModel.deletionErrorMessage = nil } }
            )
        ) {
            Button(voiceOver("alert.ok", "확인"), role: .cancel) {}
        } message: {
            Text(viewModel.deletionErrorMessage ?? "")
        }
    }

    // MARK: - Private

    /// 탈퇴 성공 → 세션 갱신 (계정이 없으므로 signedOut → 로그인 화면)
    private func deleteAccount(_ action: () async -> Bool) async {
        if await action() {
            await session.refresh()
        }
    }
}

private extension AccountDeletionView {
    enum Layout {
        /// 타이틀과 정책 박스 사이
        static let titleSpacing: CGFloat = 32
        static let displayTracking: CGFloat = -0.56
        static let boxBottomPadding: CGFloat = 12
        static let bottomButtonPadding: CGFloat = 12
    }
}

#Preview {
    let services = AppServices.mock
    NavigationStack {
        AccountDeletionView(viewModel: SettingsViewModel(userId: "user-1", services: services))
    }
    .environment(SessionStore(services: services))
}
