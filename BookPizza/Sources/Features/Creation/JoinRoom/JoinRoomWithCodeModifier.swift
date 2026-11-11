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
            .alert("초대코드로 참여하기", isPresented: $isPresented) {
                TextField("초대 코드", text: $viewModel.code)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                Button("취소", role: .cancel) {
                    viewModel.reset()
                }
                Button("입장하기") {
                    Task { await checkRoom() }
                }
                .disabled(!viewModel.canSubmit)
            } message: {
                Text("방장에게 전달받은 코드 6자리를 입력해 입장하세요.")
            }
            // 2. 입장할 수 없을 때 안내
            .alert(
                "안내",
                isPresented: rejectionBinding,
                presenting: viewModel.rejection
            ) { rejection in
                if rejection.allowsRetry {
                    Button("다시 입력") {
                        isPresented = true  // 입력한 코드는 남겨둠 (오타만 고치면 되게)
                    }
                }
                Button("확인", role: .cancel) {
                    viewModel.reset()
                }
            } message: { rejection in
                Text(rejection.message)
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
