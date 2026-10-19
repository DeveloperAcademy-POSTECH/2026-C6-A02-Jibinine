//
//  Participant+Mock.swift
//  BookPizza
//
//  Created by kosoobin on 10/2/26.
//

import Foundation

// 프리뷰용 목업 데이터 (Room+Mock, AppUser+Mock의 id와 맞춰져 있음)
nonisolated extension Participant {
    static let mock = mocks[0]

    static let mocks: [Participant] = [
        // room-1 지빈이네 (book-1, 240쪽) - 진행 중
        make(room: "room-1", user: "user-1", color: .color1, page: 96, joined: .mock(2026, 1, 3)),
        make(room: "room-1", user: "user-2", color: .color2, page: 200, joined: .mock(2026, 1, 3)),
        make(room: "room-1", user: "user-3", color: .color3, page: 60, joined: .mock(2026, 1, 4)),
        make(room: "room-1", user: "user-4", color: .color4, page: 120, joined: .mock(2026, 1, 5)),
        // room-2 치즈피자 (book-2, 320쪽) - 진행 중 (방장 혼자)
        make(room: "room-2", user: "user-1", color: .color2, page: 0, joined: .mock(2026, 10, 1)),
        // room-3 그루비룸 책 읽자잉 (book-3, 200쪽) - 전원 완독
        make(room: "room-3", user: "user-1", color: .color1, page: 200, joined: .mock(2026, 1, 3), finished: .mock(2026, 9, 1)),
        make(room: "room-3", user: "user-5", color: .color5, page: 200, joined: .mock(2026, 1, 3), finished: .mock(2026, 8, 28)),
        make(room: "room-3", user: "user-6", color: .color6, page: 200, joined: .mock(2026, 1, 3), finished: .mock(2026, 9, 2))
    ]

    /// 특정 방의 목업 참여자
    static func mocksInRoom(_ roomId: String) -> [Participant] {
        mocks.filter { $0.roomId == roomId }
    }

    private static func make(room: String, user: String, color: ParticipantColor, page: Int, joined: Date, finished: Date? = nil) -> Participant {
        Participant(
            id: makeId(roomId: room, userId: user),
            roomId: room,
            userId: user,
            color: color,
            currentPage: page,
            joinedAt: joined,
            finishedAt: finished
        )
    }
}
