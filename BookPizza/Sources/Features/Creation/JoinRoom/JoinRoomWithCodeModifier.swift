//
//  JoinRoomWithCodeModifier.swift
//  BookPizza
//
//  Created by kosoobin on 10/19/26.
//

import SwiftUI

/// "초대코드로 참여하기" 전체 흐름
/// 코드 입력 다이얼로그 → 방 확인(로딩) → 안내 알럿 또는 토핑 선택(전체 화면) → 입장
/// - 어느 화면에서든 `.joinRoomWithCode(...)` 한 줄로 붙여 쓰기 위한 모디파이어
struct JoinRoomWithCodeModifier: ViewModifier {
    @Environment(\.voiceOverLocalization) private var voiceOver
    /// 코드 입력 다이얼로그 표시 여부 (부모의 "초대코드로 참여하기" 버튼이 true로 바꿈)
    @Binding var isPresented: Bool
    @State private var viewModel: JoinRoomViewModel
    /// 확인을 통과한 방 → 토핑 선택 화면 표시
    @State private var roomToJoin: Room?
    /// 입장을 마친 방 (전체 화면이 완전히 닫힌 뒤 부모에게 전달)
    @State private var enteredRoom: Room?

    private let userID: AppUser.ID
    private let services: AppServices
    private let onEnterRoom: (Room) -> Void

    init(
        isPresented: Binding<Bool>,
        userID: AppUser.ID,
        services: AppServices,
        onEnterRoom: @escaping (Room) -> Void
    ) {
        _isPresented = isPresented
        _viewModel = State(initialValue: JoinRoomViewModel(userID: userID, services: services))
        self.userID = userID
        self.services = services
        self.onEnterRoom = onEnterRoom
    }

    func body(content: Content) -> some View {
        content
            .overlay {
                if viewModel.isChecking {
                    checkingOverlay
                }
            }
            // 1. 코드 입력
            // 알림창은 화면 글자와 VoiceOver 글자를 따로 둘 수 없어서, 문구 자체를 voiceOver(...)로 고른다
            // (영어 VoiceOver 모드일 때만 영어로 보이고 읽힌다. 그 밖에는 지금처럼 한국어)
            .alert(voiceOver("alert.joinRoom.title", "초대코드로 참여하기"), isPresented: $isPresented) {
                TextField(voiceOver("alert.joinRoom.codeField", "초대 코드"), text: $viewModel.code)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                Button(voiceOver("alert.cancel", "취소"), role: .cancel) {
                    viewModel.reset()
                }
                Button(voiceOver("alert.joinRoom.join", "입장하기")) {
                    Task { await checkRoom() }
                }
                .disabled(!viewModel.canSubmit)
            } message: {
                Text(voiceOver("alert.joinRoom.message", "방장에게 전달받은 코드 6자리를 입력해 입장하세요."))
            }
            // 2. 입장할 수 없을 때 안내
            .alert(
                voiceOver("alert.notice", "안내"),
                isPresented: rejectionBinding,
                presenting: viewModel.rejection
            ) { rejection in
                if rejection.allowsRetry {
                    Button(voiceOver("alert.joinRoom.retry", "다시 입력")) {
                        isPresented = true  // 입력한 코드는 남겨둠 (오타만 고치면 되게)
                    }
                }
                Button(voiceOver("alert.ok", "확인"), role: .cancel) {
                    viewModel.reset()
                }
            } message: { rejection in
                Text(rejectionMessage(rejection))
            }
            // 3. 토핑 선택 → 입장
            .fullScreenCover(item: $roomToJoin, onDismiss: finishJoinPresentation) { room in
                RoomJoinFlowView(
                    room: room,
                    userID: userID,
                    services: services,
                    onDismiss: { roomToJoin = nil },
                    onEnterRoom: { room in
                        enteredRoom = room
                        roomToJoin = nil
                    }
                )
                .environment(\.services, services)
            }
            .deferRoomJoinPushNavigation(
                while: isPresented || viewModel.isChecking || viewModel.rejection != nil || roomToJoin != nil
            )
    }

    /// 확인 중에는 화면을 살짝 덮고 다른 조작을 막음
    private var checkingOverlay: some View {
        ZStack {
            Color.black.opacity(0.1)
                .ignoresSafeArea()
            ProgressView()
                .controlSize(.large)
                .accessibilityLabel(voiceOver("creation.join.checking", "초대 코드를 확인하는 중"))
        }
    }

    /// 입장할 수 없는 이유 (한국어 문구는 ViewModel의 message와 같다)
    private func rejectionMessage(_ rejection: JoinRoomViewModel.Rejection) -> String {
        switch rejection {
        case .notFound: voiceOver("alert.joinRoom.rejection.notFound", "초대코드를 다시 확인해 주세요.")
        case .finished: voiceOver("alert.joinRoom.rejection.finished", "이미 완독한 방이에요.")
        case .alreadyJoined: voiceOver("alert.joinRoom.rejection.alreadyJoined", "이미 참여 중인 방이에요.")
        case .full: voiceOver("alert.joinRoom.rejection.full", "참여 인원이 가득 찬 방이에요.")
        case .unknown: voiceOver("alert.joinRoom.rejection.unknown", "방을 찾지 못했어요. 네트워크 연결을 확인하고 다시 시도해 주세요.")
        }
    }

    private var rejectionBinding: Binding<Bool> {
        Binding(
            get: { viewModel.rejection != nil },
            set: { isShown in
                if !isShown { viewModel.dismissRejection() }
            }
        )
    }

    private func checkRoom() async {
        guard let room = await viewModel.checkRoom() else { return }
        viewModel.reset()
        roomToJoin = room
    }

    /// 전체 화면이 완전히 닫힌 뒤 방으로 이동해, 두 화면 전환이 겹치지 않게 함
    private func finishJoinPresentation() {
        guard let room = enteredRoom else { return }
        enteredRoom = nil
        onEnterRoom(room)
    }
}

extension View {
    /// "초대코드로 참여하기" 흐름 붙이기
    /// - Parameters:
    ///   - isPresented: true가 되면 코드 입력 다이얼로그가 뜸
    ///   - onEnterRoom: 입장을 마친 방 (전체 화면이 닫힌 뒤 호출) → 방 상세로 이동 등
    func joinRoomWithCode(
        isPresented: Binding<Bool>,
        userID: AppUser.ID,
        services: AppServices,
        onEnterRoom: @escaping (Room) -> Void
    ) -> some View {
        modifier(
            JoinRoomWithCodeModifier(
                isPresented: isPresented,
                userID: userID,
                services: services,
                onEnterRoom: onEnterRoom
            )
        )
    }
}

#Preview {
    // user-5는 room-1(PZZA23)에 없음 → 입장 가능 / PZZA67 → 완독 안내 / 아무 코드 → 다시 확인 안내
    @Previewable @State var isPresented = false
    @Previewable @State var enteredRoomName: String?

    VStack(spacing: 16) {
        Button("초대코드로 참여하기") { isPresented = true }
        if let enteredRoomName {
            Text("입장: \(enteredRoomName)")
        }
    }
    .joinRoomWithCode(
        isPresented: $isPresented,
        userID: "user-5",
        services: .mock,
        onEnterRoom: { enteredRoomName = $0.name }
    )
}
