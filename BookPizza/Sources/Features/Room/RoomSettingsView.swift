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
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// 항목 아이콘(모드·토핑·초대코드·복사) 배율: 글자와 같이 커지되 1.5배까지
    @CappedScaledMetric private var iconScale: CGFloat = 1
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

    private var stacksFields: Bool { (!AppLayout.isPhone && windowLayout.width < 500) || isLarge }

    /// 접근성 글자 크기(AX1~AX5): 입력칸 옆 버튼(수정하기·복사하기)을 아래로 내려 전체 폭으로 둔다
    /// - 옆에 두면 버튼 폭(112~140)이 좁아 "수정하/기"처럼 글자가 끊기거나 칸 밖으로 넘친다
    private var isLarge: Bool { dynamicTypeSize.isAccessibilitySize }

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
                    .accessibilityLabel(voiceOver("room.settings.title", "방 설정"))
                    .accessibilityAddTraits(.isHeader)

                // 방 만들기에서 방 이름 칸과 "책 고르기" 사이에 보이는 간격(32 + 머리 버튼 높이 정렬 약 13)과 맞춘다
                // 방 이름 안내 문구도 이 간격 안에 띄운다
                VStack(alignment: .leading, spacing: 48) {
                    roomNameSection
                    modeSection
                    characterSection
                    inviteCodeSection
                }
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
        // 방 이름 입력 중에도 방 나가기 버튼이 키보드 위로 따라 올라오지 않게 한다
        .keyboardStableBottomBar(spacing: 0) {
            VStack(spacing: 0) {
                if let message = viewModel.leaveErrorMessage {
                    // 확인창이 닫히는 중에도 실패 안내가 유실되지 않도록 화면에 남긴다.
                    Text(message.text)
                        .accessibilityLabel(message.accessibilityText(using: voiceOver))
                        .font(Font.Pretendard.caption)
                        .foregroundStyle(Color.textError)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, windowLayout.horizontalPadding)
                        .padding(.top, 8)
                }

                Button(action: requestLeaving) {
                    Text(viewModel.isLeavingRoom ? "나가는 중…" : "방 나가기")
                        .font(Font.Pretendard.caption)
                        .foregroundStyle(Color.textSecondary)
                        .padding(.vertical, 12)
                        .padding(.horizontal, windowLayout.horizontalPadding)
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isBusy || viewModel.hasLeftRoom)
                // 누르기 전에 결과를 알 수 있게 한다 (leaveRoom이 내 메모·첨부 파일·대화·댓글을 지운 뒤 나감)
                .accessibilityLabel(viewModel.isLeavingRoom
                    ? voiceOver("room.settings.leaving", "나가는 중…")
                    : voiceOver("room.settings.leave", "방 나가기"))
                .accessibilityHint(voiceOver("room.settings.leave.hint", "방을 나가면 내가 남긴 메모와 대화, 댓글이 삭제돼요. 누르면 한 번 더 확인해요"))
            }
            .frame(maxWidth: .infinity)
            .background(Color.surfaceCanvas)
        }
        .overlay(alignment: .bottom) {
            ZStack {
                if let feedback = viewModel.feedback {
                    FeedbackToastView(message: feedback.message.text)
                        .accessibilityLabel(feedback.message.accessibilityText(using: voiceOver))
                        .padding(.horizontal, windowLayout.horizontalPadding)
                        // 하단 나가기 버튼을 가리지 않고 그 위에 표시한다.
                        .padding(.bottom, 56)
                        .reduceMotionTransition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.2), value: viewModel.feedback?.id)
        }
        // 화면 아래에 잠깐 떴다 사라지는 안내·오류는 VoiceOver 포커스가 가지 않아서 들리지 않는다 → 바로 읽어준다
        .onChange(of: viewModel.feedback?.id) { _, _ in
            announce(viewModel.feedback?.message)
        }
        .onChange(of: viewModel.roomNameErrorMessage) { _, message in announce(message) }
        .onChange(of: viewModel.toppingErrorMessage) { _, message in announce(message) }
        .onChange(of: viewModel.leaveErrorMessage) { _, message in announce(message) }
        .task(id: viewModel.feedback?.id) {
            guard let feedback = viewModel.feedback else { return }
            do {
                try await Task.sleep(for: .seconds(2))
                viewModel.dismissFeedback(id: feedback.id)
            } catch {
                // 새 안내가 표시되거나 화면을 떠나면 이전 타이머를 취소한다.
            }
        }
        .alert(voiceOver("alert.leaveRoom.title", "방에서 나갈까요?"), isPresented: $isConfirmingLeave) {
            Button(voiceOver("alert.cancel", "취소"), role: .cancel) {}
            Button(voiceOver("alert.leaveRoom.leave", "나가기"), role: .destructive) { confirmLeaving() }
        } message: {
            // 한국어 문구는 ViewModel의 leaveConfirmationMessage와 같다
            Text(viewModel.isLastParticipant
                ? voiceOver("alert.leaveRoom.message.last", "마지막 참여자가 나가면 방과 방 전용 기록·대화가 삭제돼요. 개인 책 리뷰는 유지돼요.\n다시 입장하면 진도와 완독 상태는 새로 시작해요.")
                : voiceOver("alert.leaveRoom.message", "방을 나가면 내가 남긴 메모, 대화, 댓글이 삭제돼요.\n다시 입장하면 진도와 완독 상태는 새로 시작해요. 개인 책 리뷰는 유지돼요."))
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

        let rowLayout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 10))

        return section("방 이름 수정", accessibilityTitle: voiceOver("room.settings.name.heading", "방 이름 수정")) {
            rowLayout {
                VStack(alignment: .leading, spacing: 4) {
                    TextField("", text: $viewModel.roomName)
                        .screenOnlyPlaceholder("방 이름", isShown: viewModel.roomName.isEmpty)
                        .font(Font.Pretendard.body)
                        .foregroundStyle(Color.textPrimary)
                        .autocorrectionDisabled()
                        .focused($isRoomNameFocused)
                        .submitLabel(.done)
                        .onSubmit(saveRoomName)
                        .disabled(viewModel.isBusy || viewModel.hasLeftRoom)
                        // 입력값이 있으면 placeholder("방 이름")가 사라져 무슨 칸인지 알 수 없어서 라벨을 고정한다
                        .accessibilityLabel(voiceOver("room.settings.name", "방 이름"))
                        .padding(.horizontal, 20)
                        // 기본 크기에서는 높이 52 그대로, 글자가 커지면 늘어난다
                        .padding(.vertical, 14)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Color.surfaceInput, in: RoundedRectangle(cornerRadius: 16))
                        .overlay {
                            if viewModel.roomNameErrorMessage != nil {
                                RoundedRectangle(cornerRadius: 16)
                                    .strokeBorder(Color.borderError, lineWidth: 1)
                            }
                        }

                    if let message = viewModel.roomNameErrorMessage {
                        Text(message.text)
                            .accessibilityLabel(message.accessibilityText(using: voiceOver))
                            .font(Font.Pretendard.caption)
                            .foregroundStyle(Color.textError)
                    }

                Button(action: saveRoomName) {
                    if viewModel.isSavingRoomName {
                        Text("저장 중")
                    } else {
                        Text("수정하기")
                    }
                }
                .buttonStyle(.primary)
                .frame(width: isLarge ? nil : actionButtonWidth)
                .disabled(!viewModel.canSaveRoomName)
                // "수정하기"만으로는 무엇을 수정하는지 알기 어려워서 대상을 함께 읽는다
                .accessibilityLabel(viewModel.isSavingRoomName
                    ? voiceOver("room.settings.name.saving", "방 이름 저장 중")
                    : voiceOver("room.settings.name.save", "방 이름 수정하기"))
            }
            // 안내 문구는 아래 "모드 정보"와의 간격 안에 띄워서, 문구가 생겨도 아래 내용이 밀리지 않게 한다
            // 수정하기 버튼 아래까지 너비를 써서 좁은 화면에서도 한 줄로 보이게 한다
            .inputErrorMessageOverlay(roomNameErrorText, accessibilityText: roomNameErrorAccessibilityText)
        }
    }

    /// 글자 수 초과 안내를 먼저, 없으면 빈 이름·저장 실패 안내를 보여준다
    private var roomNameErrorText: String? {
        if viewModel.isRoomNameOverLimit { return roomNameOverLimitText }
        return viewModel.roomNameErrorMessage?.text
    }

    private var roomNameErrorAccessibilityText: String? {
        if viewModel.isRoomNameOverLimit {
            return voiceOver(
                "creation.name.overLimit",
                "방 이름은 최대 \(RoomCreationViewModel.maximumRoomNameLength)자까지 작성 가능해요."
            )
        }
        return viewModel.roomNameErrorMessage?.accessibilityText(using: voiceOver)
    }

    private var roomNameOverLimitText: String {
        "방 이름은 최대 \(RoomCreationViewModel.maximumRoomNameLength)자까지 작성 가능해요."
    }

    private var modeSection: some View {
        section("모드 정보", accessibilityTitle: voiceOver("room.settings.mode.heading", "모드 정보")) {
            HStack(spacing: 6) {
                if let icon = viewModel.mode.iconAssetName {
                    Image(icon)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 20 * iconScale, height: 20 * iconScale)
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
            // 모드 이름과 함께 그 모드에서 할 수 있는 일을 읽는다 (예: "음성모드, 오직 음성메모만 사용할 수 있어요.")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(voiceOver("room.settings.mode", "방 모드"))
            .accessibilityValue(modeAccessibilityValue)
        }
    }

    private var modeAccessibilityValue: String {
        switch viewModel.mode {
        case .basic: voiceOver("room.settings.mode.basic", "기본, 텍스트, 필기를 포함한 모든 기능을 사용할 수 있어요.")
        case .voice: voiceOver("room.settings.mode.voice", "음성모드, 오직 음성메모만 사용할 수 있어요.")
        case .image: voiceOver("room.settings.mode.image", "이미지모드, 오직 이미지, 사진만 첨부할 수 있어요.")
        }
    }

    private var characterSection: some View {
        section("내 토핑 바꾸기", accessibilityTitle: voiceOver("room.settings.topping.change", "내 토핑 바꾸기")) {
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
                                .frame(width: 28 * iconScale, height: 28 * iconScale)
                                .accessibilityHidden(true)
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
                // "현재 내 토핑, 토미"처럼 한 번에 읽는다
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(voiceOver("room.settings.topping.current", "현재 내 토핑"))
                .accessibilityValue(viewModel.myCharacter?.nickname ?? voiceOver("room.settings.topping.unavailable", "토핑 정보 없음"))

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
                // 화살표 아이콘뿐인 버튼이라 이름이 없으면 "chevron-right"로 읽힌다
                .accessibilityLabel(voiceOver("room.settings.topping.change", "내 토핑 바꾸기"))
                .accessibilityHint(voiceOver("room.settings.topping.change.hint", "다른 참여자가 쓰지 않는 토핑 중에서 고를 수 있어요"))
            }

            if let message = viewModel.toppingErrorMessage {
                Text(message.text)
                    .accessibilityLabel(message.accessibilityText(using: voiceOver))
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textError)
            }
        }
    }

    private var inviteCodeSection: some View {
        section("방 초대코드", accessibilityTitle: voiceOver("room.settings.code.heading", "방 초대코드")) {
            let rowLayout = isLarge
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(spacing: 12))
            rowLayout {
                inviteCodeField
                copyInviteCodeButton
                    .frame(width: isLarge ? nil : actionButtonWidth)
            }
        }
    }

    private var inviteCodeField: some View {
        let isNarrow = contentWidth > 0 && contentWidth < 300
        return HStack(spacing: isNarrow ? 2 : (usesCompactFields ? 6 : 10)) {
            fieldLabel("초대코드", icon: "invite")
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: isNarrow ? 2 : (usesCompactFields ? 6 : 10))
            Text(viewModel.inviteCode ?? "확인할 수 없음")
                .font(Font.Pretendard.body)
                .foregroundStyle(viewModel.inviteCode == nil ? Color.textSecondary : Color.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .layoutPriority(1)
        }
        .padding(.horizontal, isNarrow ? 10 : (usesCompactFields ? 16 : 20))
        .frame(maxWidth: .infinity, minHeight: 52)
        .background(Color.surfaceCard, in: RoundedRectangle(cornerRadius: 16))
        // 초대코드는 단어처럼 읽으면 알아듣기 어려워서 한 글자씩 읽는다 ("A, B, 3, …")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voiceOver("room.settings.code", "초대코드"))
        .accessibilityValue(viewModel.inviteCode.map { Text($0).speechSpellsOutCharacters() } ?? Text(verbatim: voiceOver("room.settings.code.unavailable", "확인할 수 없음")))
        // speechSpellsOutCharacters: VoiceOver가 단어처럼 이어 읽지 않고 한 글자씩 끊어 읽음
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
                    .frame(width: 20 * iconScale, height: 20 * iconScale)
                    .accessibilityHidden(true)
                Text("복사하기")
                    // 옆 칸에 둘 때는 한 줄로 고정, 접근성 글자 크기(전체 폭)에서는 넘치면 줄바꿈
                    .fixedSize(horizontal: !isLarge, vertical: false)
            }
        }
        .buttonStyle(.primary)
        .disabled(viewModel.inviteCode == nil || viewModel.isLeavingRoom || viewModel.hasLeftRoom)
        .accessibilityLabel(voiceOver("room.settings.code.copy", "초대코드 복사하기"))
        .accessibilityHint(voiceOver("room.settings.code.copy.hint", "친구에게 보낼 수 있게 초대코드를 복사해요"))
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
        accessibilityTitle: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(Font.Pretendard.title2)
                .tracking(-0.36)
                // 섹션 제목: 로터의 "머리말"로 방 이름 수정 → 모드 → 토핑 → 초대코드를 바로 이동
                .accessibilityLabel(accessibilityTitle)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    /// VoiceOver 사용자에게 안내 문구를 바로 읽어준다 (포커스는 옮기지 않음)
    private func announce(_ message: RoomSettingsViewModel.Message?) {
        guard let message else { return }
        AccessibilityNotification.Announcement(message.accessibilityText(using: voiceOver)).post()
    }

    private func fieldLabel(_ title: String, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(icon)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 20 * iconScale, height: 20 * iconScale)
                .accessibilityHidden(true)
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
