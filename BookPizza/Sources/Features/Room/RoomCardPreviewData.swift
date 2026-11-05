//
//  RoomCardPreviewData.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/12/26.
//

import Foundation

/// 카드 Preview 전용 데이터. 실제 앱의 기본 데이터로 사용하지 않는다.
enum RoomCardPreviewData {
    static let reading = make(
        room: .mockReading,
        book: Book.mocks[0],
        memberCount: 4,
        overallProgress: 0.25,
        myProgress: 0.4,
        hasUnreadNotifications: true
    )
    static let finished = make(
        room: .mockFinished,
        book: Book.mocks[2],
        memberCount: 3,
        overallProgress: 1,
        myProgress: 1,
        characters: [.shrimp, .pineapple, .olive]
    )
    static let longTitle = make(
        room: .mockReading,
        book: Book.mocks[0],
        memberCount: 6,
        overallProgress: 0.75,
        myProgress: 1,
        roomName: "함께 천천히 읽으며 생각을 나누는 교환독서 방",
        bookTitle: "우리는 서로를 통해 존재한다: 함께 책을 읽고 서로의 생각을 나누는 사람들",
        characters: [.tomato, .olive, .shrimp, .pineapple, .basil, .mushroom]
    )

    static let voice = make(
        room: .mockReading,
        book: Book.mocks[0],
        memberCount: 4,
        overallProgress: 0.25,
        myProgress: 0.4,
        mode: .voice
    )
    static let image = make(
        room: .mockReading,
        book: Book.mocks[0],
        memberCount: 6,
        overallProgress: 0.75,
        myProgress: 1,
        roomName: "함께 천천히 읽으며 생각을 나누는 교환독서 방",
        mode: .image
    )

    private static func make(
        room: Room,
        book: Book,
        memberCount: Int,
        overallProgress: Double,
        myProgress: Double,
        roomName: String? = nil,
        bookTitle: String? = nil,
        characters: [RoomCardCharacter] = RoomCardCharacter.allCases,
        hasUnreadNotifications: Bool = false,
        mode: RoomMode? = nil
    ) -> RoomCardDisplayData {
        RoomCardDisplayData(
            id: room.id,
            name: roomName ?? room.name,
            bookId: book.id,
            bookTitle: bookTitle ?? book.title,
            bookAuthor: book.author,
            bookSubtitle: book.bibliographicSubtitle,
            coverImageURL: nil,
            members: zip(AppUser.mocks.prefix(memberCount), characters).map { user, character in
                RoomCardDisplayData.Member(id: user.id, nickname: user.nickname, character: character)
            },
            status: room.status,
            mode: mode ?? room.mode,
            overallProgress: overallProgress,
            myProgress: myProgress,
            readButtonTitle: room.status == .reading ? "책 이어 읽기" : "책 읽기",
            myMemberId: AppUser.mocks.first?.id,
            hasUnreadNotifications: hasUnreadNotifications
        )
    }
}
