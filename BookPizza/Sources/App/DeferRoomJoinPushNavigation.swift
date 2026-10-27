//
//  DeferRoomJoinPushNavigation.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/26/26.
//

import SwiftUI

private struct DeferRoomJoinPushNavigation: ViewModifier {
    let isDeferred: Bool
    @State private var token = UUID()

    private var router: RoomJoinPushRouter { DiscussionPushService.shared.roomJoinRouter }

    func body(content: Content) -> some View {
        content
            .onAppear { updateDeferral() }
            .onChange(of: isDeferred) { _, _ in updateDeferral() }
            .onDisappear { router.endDeferring(token) }
    }

    private func updateDeferral() {
        if isDeferred { router.beginDeferring(token) }
        else { router.endDeferring(token) }
    }
}

extension View {
    /// 읽는 중이거나 모달이 열려 있으면 푸시 이동을 보류한다. 닫힌 뒤 기존 방 열기 흐름을 재사용한다.
    func deferRoomJoinPushNavigation(while isDeferred: Bool = true) -> some View {
        modifier(DeferRoomJoinPushNavigation(isDeferred: isDeferred))
    }
}
