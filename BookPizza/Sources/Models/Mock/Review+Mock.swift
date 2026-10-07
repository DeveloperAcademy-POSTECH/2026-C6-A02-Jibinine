//
//  Review+Mock.swift
//  BookPizza
//
//  Created by kosoobin on 10/2/26.
//

import Foundation

// 프리뷰용 목업 데이터
nonisolated extension Review {
    static let mock = mocks[0]

    static let mocks: [Review] = [
        Review(id: "review-1", userId: "user-1", bookId: "book-2", roomId: nil, rating: 5.0, content: "교환 독서하기 너무 좋은 책이에요. 즐겁게 읽었습니다 !", createdAt: .mock(2026, 9, 21)),
        Review(id: "review-2", userId: "user-3", bookId: "book-2", roomId: nil, rating: 3.5, content: "생각할 거리가 많았어요.", createdAt: .mock(2026, 8, 30)),
        Review(id: "review-3", userId: "user-1", bookId: "book-3", roomId: "room-3", rating: 4.5, content: "메이트들 메모 덕분에 다시 읽고 싶어졌어요.", createdAt: .mock(2026, 9, 2)),
        Review(id: "review-4", userId: "user-6", bookId: "book-3", roomId: "room-3", rating: 4.0, content: "천천히 읽기 좋았어요.", createdAt: .mock(2026, 9, 3))
    ]
}
