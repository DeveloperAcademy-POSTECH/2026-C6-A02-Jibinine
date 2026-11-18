//
//  SettingsView.swift
//  BookPizza
//
//  Created by kosoobin on 10/16/26.
//

import SwiftUI

/// 마이페이지 설정 화면
/// - 닉네임 수정 / 앱 알림 설정 / 하단 로그아웃 · 탈퇴하기(→ AccountDeletionView)
struct SettingsView: View {
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverEnabled
    @Environment(SessionStore.self) private var session
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var viewModel: SettingsViewModel

    /// 입력칸 아래로 "수정하기" 버튼을 내리는 경우
    /// - 좁은 iPad 창, 또는 접근성 글자 크기(옆에 두면 버튼 폭 112~140이 좁아 "수정하/기"처럼 끊김)
    private var stacksNicknameFields: Bool {
        (!AppLayout.isPhone && windowLayout.width < 500) || dynamicTypeSize.isAccessibilitySize
    }

    private var saveButtonWidth: CGFloat? {
        guard !stacksNicknameFields else { return nil }
        return !AppLayout.isPhone && windowLayout.isCompact ? 112 : Layout.saveButtonWidth
    }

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
                    .accessibilityLabel(voiceOver("profile.settings.title", "설정"))

                // 닉네임 수정과 앱 알림 설정 사이는 방 설정의 섹션 간격과 맞춘다
                // 닉네임 안내 문구도 이 간격 안에 띄운다
                VStack(alignment: .leading, spacing: Layout.settingSectionSpacing) {
                    nicknameSection
                    notificationSection
                }
            }
            .padding(.horizontal, windowLayout.horizontalPadding)
            .padding(.top, windowLayout.contentTopPadding(iPad: 24))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.surfaceCanvas)
        // 뒤로가기를 본문 좌우 여백에 맞춘 상단 줄
        .navigationHeader()
        // 닉네임 입력 중에도 하단 버튼이 키보드 위로 따라 올라오지 않게 한다
        .keyboardStableBottomBar {
            accountButtons
        }
        .task {
            await viewModel.load()
        }
        // 로그아웃 확인
        .alert(voiceOver("alert.signOut.title", "로그아웃 하시겠습니까?"), isPresented: $viewModel.isConfirmingSignOut) {
            Button(voiceOver("alert.cancel", "취소"), role: .cancel) {}
            Button(voiceOver("profile.settings.signOut", "로그아웃")) {
                Task { await session.signOut() }
            }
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
                .accessibilityAddTraits(.isHeader)
                .accessibilityLabel(voiceOver("profile.settings.nickname", "닉네임 수정"))

            let layout = stacksNicknameFields
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Layout.nicknameSpacing))
                : AnyLayout(HStackLayout(spacing: Layout.nicknameSpacing))
            layout {
                // 글자 수 제한은 입력칸(maxLength) 대신 ViewModel에서 잘라서, 넘겨 입력하려 한 것을 알 수 있게 한다
                AuthTextField(
                    placeholder: String(localized: "닉네임 (최대 \(ProfileSetupViewModel.nicknameMaxLength)자)"),
                    text: $viewModel.nickname,
                    fieldName: voiceOver("auth.field.nickname", "닉네임"),
                    fieldHint: voiceOver("auth.field.nicknameLimit", "최대 \(ProfileSetupViewModel.nicknameMaxLength)자"),
                    isInvalid: viewModel.isNicknameOverLimit || viewModel.isNicknameEmpty
                )
                .onChange(of: viewModel.nickname) { _, _ in
                    viewModel.limitNicknameLength()
                }
                .textContentType(.name)
                .submitLabel(.done)
                .onSubmit {
                    Task { await saveNickname() }
                }

                Button {
                    Task { await saveNickname() }
                } label: {
                    Text("수정하기")
                }
                .buttonStyle(.primary)
                .frame(width: saveButtonWidth)
                .disabled(!viewModel.canSaveNickname)
                // 수정 대상과 저장 중 상태를 함께 안내한다.
                .accessibilityLabel(viewModel.isSavingNickname
                    ? voiceOver("profile.settings.nicknameSaving", "닉네임 저장 중")
                    : voiceOver("profile.settings.nicknameSave", "닉네임 수정하기"))
            }
            // 안내 문구는 아래 "앱 알림 설정"과의 간격 안에 띄워서, 문구가 생겨도 아래 내용이 밀리지 않게 한다
            // 수정하기 버튼 아래까지 너비를 써서 좁은 화면에서도 한 줄로 보이게 한다
            .inputErrorMessageOverlay(nicknameErrorText, accessibilityText: nicknameErrorAccessibilityText)
        }
    }

    /// 글자 수 초과 안내를 먼저, 없으면 빈 칸 안내를 보여준다
    private var nicknameErrorText: String? {
        if viewModel.isNicknameOverLimit {
            return String(localized: "닉네임은 최대 \(ProfileSetupViewModel.nicknameMaxLength)자까지 작성 가능해요.")
        }
        if viewModel.isNicknameEmpty { return String(localized: "닉네임을 입력해 주세요.") }
        return nil
    }

    private var nicknameErrorAccessibilityText: String? {
        if viewModel.isNicknameOverLimit {
            return voiceOver(
                "profile.settings.nicknameOverLimit",
                "닉네임은 최대 \(ProfileSetupViewModel.nicknameMaxLength)자까지 작성 가능해요."
            )
        }
        if viewModel.isNicknameEmpty { return voiceOver("auth.profile.nicknamePrompt", "닉네임을 입력해 주세요.") }
        return nil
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
            // 제목·설명을 따로 듣고 스위치를 또 듣지 않게, 스위치 하나에서 모두 읽는다
            .accessibilityHidden(true)

            Spacer()

            Toggle("앱 알림 설정", isOn: notificationBinding)
                .labelsHidden()
                .tint(Color.actionPrimaryBackground)
                .accessibilityLabel(voiceOver("profile.settings.notifications", "앱 알림 설정"))
                // "앱 알림 설정, 스위치, 켬" → (쉬고) 설명
                .accessibilityHint(voiceOver("profile.settings.notifications.hint", "앱에서 제공하는 푸시알림을 받습니다."))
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
        // 접근성 글자 크기에서는 iPhone 폭에 두 버튼이 한 줄로 안 들어가서 위아래로 쌓는다
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Layout.stackedAccountButtonSpacing))
            : AnyLayout(HStackLayout(spacing: Layout.accountButtonSpacing))

        return layout {
            Button {
                viewModel.isConfirmingSignOut = true
            } label: {
                accountButtonLabel("로그아웃")
            }
            .accessibilityLabel(voiceOver("profile.settings.signOut", "로그아웃"))
            .accessibilityHint(voiceOver("profile.settings.signOut.hint", "누르면 한 번 더 확인해요"))

            // 탈퇴 안내(정책) 화면을 거쳐서 탈퇴
            NavigationLink {
                AccountDeletionView(viewModel: viewModel)
            } label: {
                accountButtonLabel("탈퇴하기")
            }
            .accessibilityLabel(voiceOver("profile.settings.delete", "탈퇴하기"))
            .accessibilityHint(voiceOver("profile.settings.delete.hint", "탈퇴하기 전 안내를 확인하는 화면으로 이동해요"))
        }
        .font(Font.Pretendard.caption)
        .foregroundStyle(Color.textSecondary)
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .padding(.bottom, Layout.bottomPadding)
    }

    /// 작은 글자 크기만큼만 눌리던 문제를 막기 위해 글자 주변까지 최소 44pt 터치 영역을 둔다
    private func accountButtonLabel(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .padding(.horizontal, Layout.accountButtonHorizontalInset)
            .frame(minWidth: Layout.minimumHitArea, minHeight: Layout.minimumHitArea)
            .contentShape(.rect)
    }

    // MARK: - Private

    /// 닉네임 저장 후 성공하면 세션의 사용자 정보도 교체 (다른 화면에도 새 닉네임 반영)
    private func saveNickname() async {
        if let updatedUser = await viewModel.saveNickname() {
            session.updateCurrentUser(updatedUser)
            // 성공하면 화면에 따로 안내가 없어서, VoiceOver 사용자는 저장됐는지 알 수 없다 → 결과를 읽어준다
            guard isVoiceOverEnabled else { return }
            let announcement = voiceOver("profile.settings.nicknameSaved", "닉네임이 수정되었어요. 새 닉네임: \(updatedUser.nickname)")
            AccessibilityNotification.Announcement(announcement).post()
        }
    }
}

private extension SettingsView {
    enum Layout {
        /// 타이틀과 닉네임 사이
        static let sectionSpacing: CGFloat = 32
        /// 닉네임 수정과 앱 알림 설정 사이 (방 설정의 섹션 간격과 같게)
        static let settingSectionSpacing: CGFloat = 48
        static let displayTracking: CGFloat = -0.56
        static let titleTracking: CGFloat = -0.36
        /// 닉네임 제목과 입력줄 사이, 입력창과 버튼 사이
        static let nicknameSpacing: CGFloat = 16
        static let saveButtonWidth: CGFloat = 140
        static let notificationTextSpacing: CGFloat = 4
        /// 글자 사이 간격 40pt에서 버튼 좌우 터치 여백(8pt씩)을 뺀 값
        static let accountButtonSpacing: CGFloat = 24
        /// 접근성 글자 크기에서 위아래로 쌓을 때 두 버튼 사이 (붙어 보이지 않게, 잘못 누르지 않게)
        static let stackedAccountButtonSpacing: CGFloat = 16
        static let accountButtonHorizontalInset: CGFloat = 8
        /// 44pt 터치 영역 안에서 글자가 가운데 오므로, 글자 위치가 기존과 비슷하도록 아래 여백을 줄임
        static let bottomPadding: CGFloat = 0
        static let minimumHitArea: CGFloat = 44
    }
}

#Preview {
    let services = AppServices.mock
    NavigationStack {
        SettingsView(viewModel: SettingsViewModel(userId: "user-1", services: services))
    }
    .environment(SessionStore(services: services))
}
