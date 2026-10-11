//
//  RoomCardPreviewData.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/12/26.
//

#if DEBUG
import Foundation

/// 카드 Preview 전용 데이터. 실제 앱의 기본 데이터로 사용하지 않는다.
enum RoomCardPreviewData {
    static let reading = make(room: .mockReading, book: Book.mocks[0], memberCount: 4, overallProgress: 0.25, myProgress: 0.4)
    static let waiting = make(room: .mockWaiting, book: Book.mocks[1], memberCount: 1, overallProgress: 0, myProgress: 0)
    static let finished = make(room: .mockFinished, book: Book.mocks[2], memberCount: 3, overallProgress: 1, myProgress: 1)
    static let longTitle = make(
        room: .mockReading,
        book: Book.mocks[0],
        memberCount: 6,
        overallProgress: 0.75,
        myProgress: 1,
        roomName: "함께 천천히 읽으며 생각을 나누는 교환독서 방",
        bookTitle: "우리는 서로를 통해 존재한다: 함께 책을 읽고 서로의 생각을 나누는 사람들"
    )

    private static func make(
        room: Room,
        book: Book,
        memberCount: Int,
        overallProgress: Double,
        myProgress: Double,
        roomName: String? = nil,
        bookTitle: String? = nil
    ) -> RoomCardDisplayData {
        RoomCardDisplayData(
            id: room.id,
            name: roomName ?? room.name,
            bookTitle: bookTitle ?? book.title,
            bookSubtitle: "\(book.author) · \(book.publisher) · \(book.publishedYear)",
            coverImageURL: nil,
            members: AppUser.mocks.prefix(memberCount).map {
                RoomCardDisplayData.Member(id: $0.id, nickname: $0.nickname)
            },
            status: room.status,
            overallProgress: overallProgress,
            myProgress: myProgress,
            readButtonTitle: room.status == .reading ? "책 이어 읽기" : "책 읽기"
        )
    }
}
#endif
