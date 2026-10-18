//
//  SettingsView.swift
//  BookPizza
//
//  Created by kosoobin on 10/16/26.
//

import SwiftUI

/// 마이페이지 설정 화면
/// - 닉네임 수정 / 앱 알림 설정 / 하단 로그아웃 · 탈퇴하기
struct SettingsView: View {
    @Environment(SessionStore.self) private var session
    @State private var viewModel: SettingsViewModel

    init(viewModel: SettingsViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        @Bindable var viewModel = viewModel

        ScrollView {
            VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
                Text("설정")
                    .font(Font.Pretendard.display)
                    .tracking(Layout.displayTracking)
                    .foregroundStyle(Color.textPrimary)
                    .accessibilityAddTraits(.isHeader)

                nicknameSection
                notificationSection
            }
            .padding(.horizontal, Layout.horizontalPadding)
            .padding(.top, Layout.topPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.surfaceCanvas)
        .safeAreaInset(edge: .bottom) {
            accountButtons
        }
        .disabled(viewModel.isProcessing)
        .overlay {
            if viewModel.isProcessing {
                ProgressView()
            }
        }
        .task {
            await viewModel.load()
        }
        // 로그아웃 확인
        .alert("로그아웃 하시겠습니까?", isPresented: $viewModel.isConfirmingSignOut) {
            Button("취소", role: .cancel) {}
            Button("로그아웃") {
                Task { await session.signOut() }
            }
        }
        // 탈퇴 확인 (Apple 계정)
        .alert("정말 탈퇴할까요?", isPresented: $viewModel.isConfirmingAppleDeletion) {
            Button("취소", role: .cancel) {}
            Button("탈퇴하기", role: .destructive) {
                Task { await deleteAccount { await viewModel.deleteWithApple() } }
            }
        } message: {
            Text(Self.deletionWarning + "\n본인 확인을 위해 Apple 로그인을 한 번 더 진행해요.")
        }
        // 탈퇴 확인 + 비밀번호 입력 (이메일 계정)
        .alert("정말 탈퇴할까요?", isPresented: $viewModel.isAskingPassword) {
            SecureField("비밀번호", text: $viewModel.password)
            Button("취소", role: .cancel) {
                viewModel.password = ""
            }
            Button("탈퇴하기", role: .destructive) {
                Task { await deleteAccount { await viewModel.deleteWithPassword() } }
            }
        } message: {
            Text(Self.deletionWarning + "\n본인 확인을 위해 비밀번호를 입력해 주세요.")
        }
        // 에러 등 안내
        .alert(
            viewModel.alert?.title ?? "",
            isPresented: Binding(
                get: { viewModel.alert != nil },
                set: { if !$0 { viewModel.alert = nil } }
            )
        ) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(viewModel.alert?.message ?? "")
        }
    }

    // MARK: - 닉네임 수정

    private var nicknameSection: some View {
        VStack(alignment: .leading, spacing: Layout.nicknameSpacing) {
            Text("닉네임 수정")
                .font(Font.Pretendard.title2)
                .tracking(Layout.titleTracking)
                .foregroundStyle(Color.textPrimary)

            HStack(spacing: Layout.nicknameSpacing) {
                AuthTextField(
                    placeholder: "닉네임 (최대 \(ProfileSetupViewModel.nicknameMaxLength)자)",
                    text: $viewModel.nickname
                )
                .textContentType(.name)
                .submitLabel(.done)
                .onSubmit {
                    Task { await saveNickname() }
                }

                Button {
                    Task { await saveNickname() }
                } label: {
                    if viewModel.isSavingNickname {
                        ProgressView()
                            .tint(Color.textOnAccent)
                    } else {
                        Text("수정하기")
                    }
                }
                .buttonStyle(.primary)
                .frame(width: Layout.saveButtonWidth)
                .disabled(!viewModel.canSaveNickname)
            }
        }
    }

    // MARK: - 앱 알림 설정

    private var notificationSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: Layout.notificationTextSpacing) {
                Text("앱 알림 설정")
                    .font(Font.Pretendard.title2)
                    .tracking(Layout.titleTracking)
                    .foregroundStyle(Color.textPrimary)

                Text("앱에서 제공하는 푸시알림을 받습니다.")
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textSecondary)
            }

            Spacer()

            Toggle("앱 알림 설정", isOn: notificationBinding)
                .labelsHidden()
                .tint(Color.actionPrimaryBackground)
        }
    }

    /// 토글은 Binding이 필요한데, 저장은 비동기라서 set에서 Task로 ViewModel 호출
    private var notificationBinding: Binding<Bool> {
        Binding(
            get: { viewModel.isNotificationEnabled },
            set: { isOn in
                Task { await viewModel.setNotificationEnabled(isOn) }
            }
        )
    }

    // MARK: - 하단 로그아웃 / 탈퇴하기

    private var accountButtons: some View {
        HStack(spacing: Layout.accountButtonSpacing) {
            Button("로그아웃") {
                viewModel.isConfirmingSignOut = true
            }

            Button("탈퇴하기") {
                // TODO: Step 7 - 탈퇴 안내 화면으로 이동
                viewModel.requestDeletion()
            }
        }
        .font(Font.Pretendard.caption)
        .foregroundStyle(Color.textSecondary)
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .padding(.bottom, Layout.bottomPadding)
    }

    // MARK: - Private

    private static let deletionWarning = "참여 중인 교환독서에서 모두 나가고 계정 정보가 삭제돼요. 되돌릴 수 없어요."

    /// 닉네임 저장 후 성공하면 세션의 사용자 정보도 교체 (다른 화면에도 새 닉네임 반영)
    private func saveNickname() async {
        if let updatedUser = await viewModel.saveNickname() {
            session.updateCurrentUser(updatedUser)
        }
    }

    private func deleteAccount(_ action: () async -> Bool) async {
        if await action() {
            await session.refresh() // 계정이 없으므로 → signedOut → 로그인 화면
        }
    }
}

private extension SettingsView {
    enum Layout {
        static let horizontalPadding: CGFloat = 32
        static let topPadding: CGFloat = 24
        /// 타이틀 · 닉네임 · 알림 사이
        static let sectionSpacing: CGFloat = 32
        static let displayTracking: CGFloat = -0.56
        static let titleTracking: CGFloat = -0.36
        /// 닉네임 제목과 입력줄 사이, 입력창과 버튼 사이
        static let nicknameSpacing: CGFloat = 16
        static let saveButtonWidth: CGFloat = 140
        static let notificationTextSpacing: CGFloat = 4
        static let accountButtonSpacing: CGFloat = 40
        static let bottomPadding: CGFloat = 12
    }
}

#Preview {
    let services = AppServices.mock
    NavigationStack {
        SettingsView(viewModel: SettingsViewModel(userId: "user-1", services: services))
    }
    .environment(SessionStore(services: services))
}
