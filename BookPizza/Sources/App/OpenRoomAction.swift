//
//  OpenRoomAction.swift
//  BookPizza
//

import SwiftUI

/// 다른 탭에서 교환독서 방 상세를 열도록 MainTabView에 요청하는 동작입니다.
/// MainTabView 밖의 Preview에서는 기본 no-op으로 동작합니다.
nonisolated struct OpenRoomAction: Sendable {
    private let action: @MainActor @Sendable (Room.ID) -> Void

    init(_ action: @escaping @MainActor @Sendable (Room.ID) -> Void) {
        self.action = action
    }

    @MainActor
    func callAsFunction(_ roomID: Room.ID) {
        action(roomID)
    }
}

private nonisolated struct OpenRoomActionKey: EnvironmentKey {
    static let defaultValue = OpenRoomAction { _ in }
}

extension EnvironmentValues {
    var openRoom: OpenRoomAction {
        get { self[OpenRoomActionKey.self] }
        set { self[OpenRoomActionKey.self] = newValue }
    }
}
