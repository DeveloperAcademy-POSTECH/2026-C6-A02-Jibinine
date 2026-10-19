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

    static let completedRooms = makeCompletedRooms(count: 6)
    static let manyCompletedRooms = makeCompletedRooms(count: 13)
    static let allRooms = rooms + completedRooms

    static func coverAssetName(for roomId: String) -> String? {
        if let index = manyCompletedRooms.firstIndex(where: { $0.id == roomId }) {
            return Book.mockCoverAssetNames[Book.mocks[index % Book.mocks.count].id]
        }
        return switch roomId {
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

    private static func makeCompletedRooms(count: Int) -> [RoomCardDisplayData] {
        let toppingGroups: [[RoomCardCharacter]] = [
            RoomCardCharacter.allCases,
            [.tomato, .shrimp],
            [.basil, .pineapple, .olive],
            [.mushroom],
            [.pineapple, .mushroom, .olive],
            [.tomato]
        ]
        return (0..<count).map { index in
            let book = Book.mocks[index % Book.mocks.count]
            let toppings = toppingGroups[index % toppingGroups.count]
            return RoomCardDisplayData(
                id: "home-preview-completed-\(index)",
                name: index == 1 ? "끝까지 함께 읽으며 이야기를 나눈 친구들" : "완독 피자 \(index + 1)",
                bookTitle: book.title,
                bookSubtitle: "\(book.author) · \(book.publisher) · \(book.publishedYear)",
                coverImageURL: nil,
                members: toppings.enumerated().map { memberIndex, topping in
                    .init(id: "user-\(memberIndex + 1)", nickname: "메이트 \(memberIndex + 1)", character: topping)
                },
                status: .finished,
                overallProgress: 1,
                myProgress: 1,
                readButtonTitle: "책 읽기",
                myMemberId: "user-1"
            )
        }
    }
}
