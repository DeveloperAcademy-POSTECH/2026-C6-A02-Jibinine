//
//  RoomSettingsView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/17/26.
//

import SwiftUI
import UIKit

/// 방 이름·모드·내 토핑·초대코드를 보여주는 방 설정 화면.
struct RoomSettingsView: View {
    @Environment(\.appWindowLayout) private var windowLayout
    @State private var viewModel: RoomSettingsViewModel
    @FocusState private var isRoomNameFocused: Bool
    @State private var isConfirmingLeave = false
    @State private var toppingSelection: ToppingSelection?
    @State private var contentWidth: CGFloat = 0

    private let onRoomNameSaved: (String, String) -> Void
    private let onCharacterSaved: (String, String, RoomCardCharacter) -> Void
    private let onRoomLeft: (String) -> Void

    private var actionButtonWidth: CGFloat {
        let preferredWidth: CGFloat = windowLayout.usesCompactLayout ? 112 : 140
        guard contentWidth > 0 else { return preferredWidth }
        return min(preferredWidth, max(88, contentWidth * 0.32))
    }

    private var stacksFields: Bool { !AppLayout.isPhone && windowLayout.width < 500 }

    private var usesCompactFields: Bool {
        windowLayout.usesCompactLayout || (contentWidth > 0 && contentWidth < 400)
    }

    init(
        viewModel: RoomSettingsViewModel,
        onRoomNameSaved: @escaping (String, String) -> Void = { _, _ in },
        onCharacterSaved: @escaping (String, String, RoomCardCharacter) -> Void = { _, _, _ in },
        onRoomLeft: @escaping (String) -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onRoomNameSaved = onRoomNameSaved
        self.onCharacterSaved = onCharacterSaved
        self.onRoomLeft = onRoomLeft
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                Text("방 설정")
                    .font(Font.Pretendard.display)
                    .tracking(-0.56)

                roomNameSection
                modeSection
                characterSection
                inviteCodeSection
            }
            .foregroundStyle(Color.textPrimary)
            .padding(.horizontal, windowLayout.horizontalPadding)
            .padding(.top, windowLayout.contentTopPadding(iPad: 48))
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { geometry in
                max(0, geometry.size.width - windowLayout.horizontalPadding * 2)
            } action: { width in
                contentWidth = width
            }
        }
        .deferRoomJoinPushNavigation()
        .scrollDismissesKeyboard(.interactively)
        .background(Color.surfaceCanvas.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if let message = viewModel.leaveErrorMessage {
                    // 확인창이 닫히는 중에도 실패 안내가 유실되지 않도록 화면에 남긴다.
                    Text(message)
                        .font(Font.Pretendard.caption)
                        .foregroundStyle(Color.textError)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, windowLayout.horizontalPadding)
                        .padding(.top, 8)
                }

                Button(action: requestLeaving) {
                    HStack(spacing: 8) {
                        if viewModel.isLeavingRoom {
                            ProgressView()
                                .controlSize(.small)
                        }
                        Text(viewModel.isLeavingRoom ? "나가는 중…" : "방 나가기")
                    }
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textSecondary)
                    .padding(.vertical, 12)
                    .padding(.horizontal, windowLayout.horizontalPadding)
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isBusy || viewModel.hasLeftRoom)
            }
            .frame(maxWidth: .infinity)
            .background(Color.surfaceCanvas)
        }
        .overlay(alignment: .bottom) {
            if let feedback = viewModel.feedback {
                FeedbackToastView(message: feedback.message)
                    .padding(.horizontal, windowLayout.horizontalPadding)
                    // 하단 나가기 버튼을 가리지 않고 그 위에 표시한다.
                    .padding(.bottom, 56)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: viewModel.feedback?.id)
        .task(id: viewModel.feedback?.id) {
            guard let feedback = viewModel.feedback else { return }
            do {
                try await Task.sleep(for: .seconds(2))
                viewModel.dismissFeedback(id: feedback.id)
            } catch {
                // 새 안내가 표시되거나 화면을 떠나면 이전 타이머를 취소한다.
            }
        }
        .alert("방에서 나갈까요?", isPresented: $isConfirmingLeave) {
            Button("취소", role: .cancel) {}
            Button("나가기", role: .destructive) { confirmLeaving() }
        } message: {
            Text(viewModel.leaveConfirmationMessage)
        }
        .fullScreenCover(item: $toppingSelection) { selection in
            NavigationStack {
                RoomToppingSelectionView(
                    viewModel: selection.viewModel,
                    onDismiss: { toppingSelection = nil },
                    onComplete: { completion in
                        guard case .colorUpdated(let color) = completion,
                              let change = viewModel.applyUpdatedColor(color) else { return }
                        toppingSelection = nil
                        onCharacterSaved(viewModel.roomId, change.userId, change.character)
                    }
                )
            }
            .interactiveDismissDisabled(selection.viewModel.submissionState == .submitting)
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
    }

    private var roomNameSection: some View {
        @Bindable var viewModel = viewModel

        return section("방 이름 수정") {
            let layout = stacksFields
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
            layout {
                VStack(alignment: .leading, spacing: 4) {
                    TextField("방 이름", text: $viewModel.roomName)
                        .font(Font.Pretendard.body)
                        .foregroundStyle(Color.textPrimary)
                        .autocorrectionDisabled()
                        .focused($isRoomNameFocused)
                        .submitLabel(.done)
                        .onSubmit(saveRoomName)
                        .disabled(viewModel.isBusy || viewModel.hasLeftRoom)
                        .padding(.horizontal, 20)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(Color.surfaceInput, in: RoundedRectangle(cornerRadius: 16))
                        .overlay {
                            if viewModel.roomNameErrorMessage != nil {
                                RoundedRectangle(cornerRadius: 16)
                                    .strokeBorder(Color.borderError, lineWidth: 1)
                            }
                        }

                    if let message = viewModel.roomNameErrorMessage {
                        Text(message)
                            .font(Font.Pretendard.caption)
                            .foregroundStyle(Color.textError)
                    }
                }

                Button(action: saveRoomName) {
                    if viewModel.isSavingRoomName {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                                .tint(Color.textOnAccent)
                            Text("저장 중")
                        }
                    } else {
                        Text("수정하기")
                    }
                }
                .buttonStyle(.primary)
                .frame(width: stacksFields ? nil : actionButtonWidth)
                .disabled(!viewModel.canSaveRoomName)
            }
        }
    }

    private var modeSection: some View {
        section("모드 정보") {
            HStack(spacing: 6) {
                if let icon = viewModel.mode.iconAssetName {
                    Image(icon)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 20, height: 20)
                        .foregroundStyle(Color.iconAccent)
                        .accessibilityHidden(true)
                }
                Text(viewModel.mode.title)
                    .font(Font.Pretendard.headline)
                    .foregroundStyle(Color.textAccent)
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(Color.surfaceCard, in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private var characterSection: some View {
        section("내 토핑 바꾸기") {
            HStack(spacing: 12) {
                let fieldLayout = stacksFields
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                    : AnyLayout(HStackLayout(spacing: 10))
                fieldLayout {
                    fieldLabel("현재 내 토핑", icon: "pizza")
                    if !stacksFields { Spacer(minLength: 10) }

                    if let character = viewModel.myCharacter {
                        HStack(spacing: 6) {
                            Image(character.assetName)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 28, height: 28)
                            Text(character.nickname)
                                .font(Font.Pretendard.headline)
                                .foregroundStyle(characterTextColor(character))
                        }
                    } else {
                        Text("토핑 정보 없음")
                            .font(Font.Pretendard.body)
                            .foregroundStyle(Color.textSecondary)
                    }
                }
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(minHeight: 52)
                .padding(.vertical, stacksFields ? 8 : 0)
                .background(Color.surfaceCard, in: RoundedRectangle(cornerRadius: 16))

                Button(action: openToppingSelection) {
                    Image("chevron-right")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.primary)
                .frame(width: 52)
                .clipShape(.circle)
                .disabled(viewModel.isBusy || viewModel.hasLeftRoom)
            }

            if let message = viewModel.toppingErrorMessage {
                Text(message)
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textError)
            }
        }
    }

    private var inviteCodeSection: some View {
        section("방 초대코드") {
            let layout = stacksFields
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(spacing: 12))
            layout {
                inviteCodeField
                copyInviteCodeButton
                    .frame(width: stacksFields ? nil : actionButtonWidth)
            }
        }
    }

    private var inviteCodeField: some View {
        HStack(spacing: usesCompactFields ? 6 : 10) {
            fieldLabel("초대코드", icon: "invite")
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: usesCompactFields ? 6 : 10)
            Text(viewModel.inviteCode ?? "확인할 수 없음")
                .font(Font.Pretendard.body)
                .foregroundStyle(viewModel.inviteCode == nil ? Color.textSecondary : Color.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .layoutPriority(1)
        }
        .padding(.horizontal, usesCompactFields ? 16 : 20)
        .frame(maxWidth: .infinity, minHeight: 52)
        .background(Color.surfaceCard, in: RoundedRectangle(cornerRadius: 16))
    }

    private var copyInviteCodeButton: some View {
        Button {
            viewModel.copyInviteCode { UIPasteboard.general.string = $0 }
        } label: {
            HStack(spacing: 4) {
                Image("copy")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
                Text("복사하기")
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .buttonStyle(.primary)
        .disabled(viewModel.inviteCode == nil || viewModel.isLeavingRoom || viewModel.hasLeftRoom)
    }

    private func saveRoomName() {
        guard viewModel.canSaveRoomName else { return }
        isRoomNameFocused = false
        Task {
            if let name = await viewModel.saveRoomName() {
                onRoomNameSaved(viewModel.roomId, name)
            }
        }
    }

    private struct ToppingSelection: Identifiable {
        let id = UUID()
        let viewModel: RoomToppingSelectionViewModel
    }

    private func openToppingSelection() {
        isRoomNameFocused = false
        guard let selectionViewModel = viewModel.makeToppingSelectionViewModel() else { return }
        // 열 때마다 새로 조회해 다른 참여자가 현재 사용 중인 토핑을 반영한다.
        toppingSelection = ToppingSelection(viewModel: selectionViewModel)
    }

    private func requestLeaving() {
        isRoomNameFocused = false
        if viewModel.prepareToLeave() {
            isConfirmingLeave = true
        }
    }

    private func confirmLeaving() {
        Task {
            if await viewModel.leaveRoom() {
                // 설정 화면에서 두 번 dismiss하지 않고, 목록을 소유한 부모가 한 번에 이동하도록 한다.
                onRoomLeft(viewModel.roomId)
            }
        }
    }

    private func section<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(Font.Pretendard.title2)
                .tracking(-0.36)
            content()
        }
    }

    private func fieldLabel(_ title: String, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(icon)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 20, height: 20)
            Text(title)
                .font(Font.Pretendard.headline)
        }
        .foregroundStyle(Color.textAccent)
    }

    private func characterTextColor(_ character: RoomCardCharacter) -> Color {
        switch character {
        case .basil: .textCharacterBasil
        case .mushroom: .textCharacterMushroom
        case .tomato: .textCharacterTomato
        case .olive: .textCharacterOlive
        case .shrimp: .textCharacterShrimp
        case .pineapple: .textCharacterPineapple
        }
    }
}

private struct RoomSettingsPreview: View {
    private enum Scenario: String, CaseIterable, Identifiable {
        case group = "여러 명"
        case last = "마지막 1명"
        case missing = "참여 정보 없음"
        case failed = "나가기 실패"

        var id: Self { self }
    }

    @State private var scenario = Scenario.group
    @State private var mode = RoomMode.basic
    @State private var viewModel: RoomSettingsViewModel
    @State private var didLeaveRoom = false

    init() {
        RoomPreviewFonts.registerIfNeeded()
        _viewModel = State(initialValue: Self.makeViewModel(for: .group))
    }

    var body: some View {
        VStack(spacing: 0) {
            NavigationStack {
                if didLeaveRoom {
                    Text("나가기 완료 · Preview")
                        .font(Font.Pretendard.title2)
                } else {
                    RoomSettingsView(viewModel: viewModel, onRoomLeft: { _ in didLeaveRoom = true })
                        .id(ObjectIdentifier(viewModel))
                }
            }

            VStack(spacing: 8) {
                Picker("방 모드", selection: $mode) {
                    ForEach(RoomMode.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)

                HStack {
                    Picker("Preview 상태", selection: $scenario) {
                        ForEach(Scenario.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Button("Preview 초기화", action: resetPreview)
                }
            }
            .font(Font.Pretendard.caption)
            .padding(12)
        }
        .onChange(of: scenario) { _, _ in resetPreview() }
        .onChange(of: mode) { _, _ in resetPreview() }
    }

    private func resetPreview() {
        viewModel = Self.makeViewModel(for: scenario, mode: mode)
        didLeaveRoom = false
    }

    private static func makeViewModel(for scenario: Scenario, mode: RoomMode = .basic) -> RoomSettingsViewModel {
        guard let detail = RoomListPreviewData.detail(for: Room.mockReading.id) else {
            preconditionFailure("방 설정 Preview에 읽는 중 방 정보가 필요합니다.")
        }
        let myMember = detail.members.first { $0.id == detail.myMemberId }
        let members = RoomListPreviewData.makeParticipants(for: detail)
        let participants: [Participant]
        switch scenario {
        case .last: participants = members.filter { $0.userId == myMember?.userId }
        case .failed: participants = []
        case .group, .missing: participants = members
        }
        return RoomSettingsViewModel(
            roomId: detail.id,
            roomName: detail.name,
            mode: mode,
            inviteCode: detail.inviteCode,
            myCharacter: myMember?.character,
            roomService: MockRoomService(rooms: [.mockReading], participants: participants),
            currentUserId: scenario == .missing ? nil : myMember?.userId,
            participantCount: scenario == .last ? 1 : members.count
        )
    }
}

#Preview("방 설정 · 세로", traits: .portrait) {
    RoomSettingsPreview()
}

#Preview("방 설정 · 가로", traits: .landscapeRight) {
    RoomSettingsPreview()
}
