//
//  Room+Mock.swift
//  BookPizza
//
//  Created by kosoobin on 10/2/26.
//

import Foundation

// 프리뷰용 목업 데이터 (상태별로 하나씩)
nonisolated extension Room {
    /// 진행 중 (4명 참여)
    static let mockReading = Room(
        id: "room-1",
        name: "지빈이네",
        bookId: "book-1",
        hostId: "user-2",
        code: "PIZZA1",
        status: .reading,
        startDate: .mock(2026, 1, 3),
        endDate: nil
    )

    /// 대기 중 (방장 혼자)
    static let mockWaiting = Room(
        id: "room-2",
        name: "치즈피자",
        bookId: "book-2",
        hostId: "user-1",
        code: "PIZZA2",
        status: .waiting,
        startDate: .mock(2026, 10, 1),
        endDate: nil
    )

    /// 전원 완독
    static let mockFinished = Room(
        id: "room-3",
        name: "그루비룸 책 읽자잉",
        bookId: "book-3",
        hostId: "user-5",
        code: "PIZZA3",
        status: .finished,
        startDate: .mock(2026, 1, 3),
        endDate: .mock(2026, 9, 2)
    )

    static let mock = mockReading
    static let mocks: [Room] = [mockReading, mockWaiting, mockFinished]
}
