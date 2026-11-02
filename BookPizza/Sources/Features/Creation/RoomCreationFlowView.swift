//
//  RoomCreationFlowView.swift
//  BookPizza
//

import SwiftUI

/// 방 정보 입력부터 초대 코드 확인까지의 생성 흐름 조합
struct RoomCreationFlowView: View {
    @State private var creationViewModel: RoomCreationViewModel
    @State private var path: [Route] = []

    private let userID: AppUser.ID
    private let services: AppServices
    private let coverAssetNames: [Book.ID: String]
    private let onDismiss: () -> Void
    private let onEnterRoom: (Room) -> Void

    init(
        userID: AppUser.ID,
        services: AppServices,
        initialBook: Book? = nil,
        bookSelectionPolicy: RoomCreationViewModel.BookSelectionPolicy = .editable,
        coverAssetNames: [Book.ID: String] = [:],
        onDismiss: @escaping () -> Void,
        onEnterRoom: @escaping (Room) -> Void
    ) {
        self.userID = userID
        self.services = services
        self.coverAssetNames = coverAssetNames
        self.onDismiss = onDismiss
        self.onEnterRoom = onEnterRoom
        _creationViewModel = State(
            initialValue: RoomCreationViewModel(
                userID: userID,
                services: services,
                selectedBook: initialBook,
                bookSelectionPolicy: bookSelectionPolicy
            )
        )
    }

    var body: some View {
        NavigationStack(path: $path) {
            RoomCreationView(
                viewModel: creationViewModel,
                coverAssetNames: coverAssetNames,
                onBack: onDismiss,
                onProceed: proceedToToppingSelection
            )
            .navigationDestination(for: Route.self) { route in
                destination(for: route)
            }
        }
        .deferRoomJoinPushNavigation()
    }
}

private extension RoomCreationFlowView {
    enum Route: Hashable {
        case toppingSelection(roomName: String, bookID: Book.ID, roomMode: RoomMode)
        case invitationCode(Room)
    }

    /// 방 입력 결과 기반 토핑 선택 이동
    func proceedToToppingSelection(roomName: String, book: Book, roomMode: RoomMode) {
        path.append(
            .toppingSelection(
                roomName: roomName,
                bookID: book.id,
                roomMode: roomMode
            )
        )
    }

    /// 생성 단계별 화면 조합
    @ViewBuilder
    func destination(for route: Route) -> some View {
        switch route {
        case .toppingSelection(let roomName, let bookID, let roomMode):
            RoomToppingSelectionView(
                viewModel: RoomToppingSelectionViewModel(
                    mode: .create(
                        roomName: roomName,
                        bookID: bookID,
                        roomMode: roomMode
                    ),
                    userID: userID,
                    services: services
                ),
                onDismiss: onDismiss,
                onComplete: handleToppingSelectionCompletion
            )

        case .invitationCode(let room):
            RoomInvitationCodeView(
                room: room,
                onDismiss: onDismiss,
                onEnterRoom: {
                    onEnterRoom(room)
                }
            )
        }
    }

    /// 방 생성 완료 결과 기반 초대 코드 이동
    func handleToppingSelectionCompletion(
        _ completion: RoomToppingSelectionViewModel.Completion
    ) {
        guard case .roomCreated(let room) = completion else { return }
        path.append(.invitationCode(room))
    }
}

#Preview {
    RoomCreationFlowView(
        userID: AppUser.mock.id,
        services: .mock,
        initialBook: .mock,
        coverAssetNames: Book.mockCoverAssetNames,
        onDismiss: {},
        onEnterRoom: { _ in }
    )
}
