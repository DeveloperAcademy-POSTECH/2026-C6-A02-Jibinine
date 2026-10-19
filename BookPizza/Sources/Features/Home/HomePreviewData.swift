//
//  HomePreviewData.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

import Foundation

/// 최근 독서 순서와 방별 책·토핑 차이를 확인하는 Preview 전용 데이터.
enum HomePreviewData {
    static let rooms: [RoomCardDisplayData] = [
        RoomCardPreviewData.reading,
        RoomCardDisplayData(
            id: "home-preview-my-finished",
            name: "모순 함께 읽기",
            bookTitle: Book.mocks[1].title,
            bookSubtitle: "양귀자 · 쓰다 · 2013",
            coverImageURL: nil,
            members: [
                .init(id: "user-1", nickname: "잭키", character: .shrimp),
                .init(id: "user-2", nickname: "니야", character: .pineapple)
            ],
            status: .reading,
            overallProgress: 0.6,
            myProgress: 1,
            readButtonTitle: "책 읽기",
            myMemberId: "user-1"
        ),
        makeLongTitleRoom()
    ]

    static func coverAssetName(for roomId: String) -> String? {
        switch roomId {
        case RoomCardPreviewData.reading.id: "book-1"
        case "home-preview-my-finished": "book-2"
        case "home-preview-long-title": "book-1"
        default: nil
        }
    }

    private static func makeLongTitleRoom() -> RoomCardDisplayData {
        let card = RoomCardPreviewData.longTitle
        return RoomCardDisplayData(
            id: "home-preview-long-title",
            name: card.name,
            bookTitle: card.bookTitle,
            bookSubtitle: card.bookSubtitle,
            coverImageURL: nil,
            members: card.members,
            status: .reading,
            overallProgress: card.overallProgress,
            myProgress: card.myProgress,
            readButtonTitle: "책 읽기",
            myMemberId: card.myMemberId
        )
    }
}
