//
//  RoomJoinFlowView.swift
//  BookPizza
//
//  Created by kosoobin on 10/19/26.
//

import SwiftUI

/// 초대 코드로 찾은 방에 들어가는 흐름 (토핑 선택 → 입장)
/// - 코드 입력·확인은 joinRoomWithCode 모디파이어가 맡고, 통과한 방만 여기로 들어옴
struct RoomJoinFlowView: View {
    private let room: Room
    private let userID: AppUser.ID
    private let services: AppServices
    private let onDismiss: () -> Void
    private let onEnterRoom: (Room) -> Void

    init(
        room: Room,
        userID: AppUser.ID,
        services: AppServices,
        onDismiss: @escaping () -> Void,
        onEnterRoom: @escaping (Room) -> Void
    ) {
        self.room = room
        self.userID = userID
        self.services = services
        self.onDismiss = onDismiss
        self.onEnterRoom = onEnterRoom
    }

    var body: some View {
        NavigationStack {
            RoomToppingSelectionView(
                viewModel: RoomToppingSelectionViewModel(
                    mode: .join(room: room),
                    userID: userID,
                    services: services
                ),
                onDismiss: onDismiss,
                onComplete: handleCompletion
            )
        }
        .deferRoomJoinPushNavigation()
    }

    /// 입장 완료 → 상위 화면이 방으로 이동
    private func handleCompletion(_ completion: RoomToppingSelectionViewModel.Completion) {
        guard case .roomJoined(let room, _) = completion else { return }
        onEnterRoom(room)
    }
}

#Preview {
    RoomJoinFlowView(
        room: .mockReading,
        userID: "user-5",
        services: .mock,
        onDismiss: {},
        onEnterRoom: { _ in }
    )
}
