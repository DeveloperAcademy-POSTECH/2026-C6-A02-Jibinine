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

            policyBox
        }
        .padding(.horizontal, Layout.horizontalPadding)
        .padding(.top, Layout.topPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.surfaceCanvas)
        .safeAreaInset(edge: .bottom) {
            Button("상기 내용을 확인했습니다.") {
                viewModel.requestDeletion()
            }
            .buttonStyle(.primary)
            .padding(.horizontal, Layout.horizontalPadding)
            .padding(.vertical, Layout.bottomButtonPadding)
            .background(Color.surfaceCanvas)
        }
        .disabled(viewModel.isProcessing)
        .overlay {
            if viewModel.isProcessing {
                ProgressView()
                    .controlSize(.large)
            }
        }
        // 탈퇴 확인 (Apple 계정): 확인 후 Apple 로그인으로 본인 확인
        .alert("정말 탈퇴하시겠습니까?", isPresented: $viewModel.isConfirmingAppleDeletion) {
            Button("취소", role: .cancel) {}
            Button("탈퇴하기", role: .destructive) {
                Task { await deleteAccount { await viewModel.deleteWithApple() } }
            }
        } message: {
            Text("이 작업은 취소할 수 없어요.\n본인 확인을 위해 Apple 로그인을 한 번 더 진행해요.")
        }
        // 탈퇴 확인 + 비밀번호 입력 (이메일 계정)
        .alert("정말 탈퇴하시겠습니까?", isPresented: $viewModel.isAskingPassword) {
            SecureField("비밀번호", text: $viewModel.password)
            Button("취소", role: .cancel) {
                viewModel.password = ""
            }
            Button("탈퇴하기", role: .destructive) {
                Task { await deleteAccount { await viewModel.deleteWithPassword() } }
            }
        } message: {
            Text("이 작업은 취소할 수 없어요.\n본인 확인을 위해 비밀번호를 입력해 주세요.")
        }
        // 탈퇴 실패 안내
        .alert(
            "탈퇴 실패",
            isPresented: Binding(
                get: { viewModel.deletionErrorMessage != nil },
                set: { if !$0 { viewModel.deletionErrorMessage = nil } }
            )
        ) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(viewModel.deletionErrorMessage ?? "")
        }
    }

    // MARK: - 탈퇴 정책

    /// 회색 박스 안에서 스크롤되는 정책 본문
    private var policyBox: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
                Text(AccountDeletionPolicy.title)
                    .font(Font.Pretendard.title2)
                    .foregroundStyle(Color.textPrimary)

                policyText(AccountDeletionPolicy.introduction)

                ForEach(AccountDeletionPolicy.sections) { section in
                    VStack(alignment: .leading, spacing: Layout.sectionTitleSpacing) {
                        Text(section.title)
                            .font(Font.Pretendard.headline)
                            .foregroundStyle(Color.textPrimary)

                        policyText(section.body)
                    }
                }
            }
            .padding(Layout.boxPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled) // 이메일 주소 복사할 수 있게
        }
        .background(Color.surfaceInput, in: .rect(cornerRadius: Layout.boxCornerRadius))
        .padding(.bottom, Layout.boxBottomPadding)
    }

    private func policyText(_ text: String) -> some View {
        Text(text)
            .font(Font.Pretendard.body)
            .lineSpacing(Layout.bodyLineSpacing)
            .foregroundStyle(Color.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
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
        static let horizontalPadding: CGFloat = 32
        static let topPadding: CGFloat = 24
        /// 타이틀과 정책 박스 사이
        static let titleSpacing: CGFloat = 32
        static let displayTracking: CGFloat = -0.56
        static let boxPadding: CGFloat = 20
        static let boxCornerRadius: CGFloat = 16
        static let boxBottomPadding: CGFloat = 12
        /// 정책 항목 사이
        static let sectionSpacing: CGFloat = 24
        /// 항목 제목과 내용 사이
        static let sectionTitleSpacing: CGFloat = 8
        /// Body 줄 높이 20pt (폰트 16pt + 4)
        static let bodyLineSpacing: CGFloat = 4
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
