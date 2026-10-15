//
//  RoomDetailPreviewData.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/15/26.
//

import Foundation

/// 상세 Preview 전용 데이터. 실제 앱의 기본 데이터로 사용하지 않는다.
enum RoomDetailPreviewData {
    static let reading: RoomDetailDisplayData = {
        let room = Room.mockReading
        let book = Book.mock
        // book-1은 240쪽: 전체 25%, 내 진도 40%, 세 번째 참여자 45%.
        let currentPages = [96, 48, 108, 24, 36, 48]
        let members = zip(AppUser.mocks, RoomCardCharacter.allCases).enumerated().map { index, entry in
            let (user, character) = entry
            return RoomDetailDisplayData.Member(
                id: Participant.makeId(roomId: room.id, userId: user.id),
                nickname: user.nickname,
                character: character,
                currentPage: currentPages[index]
            )
        }
        return RoomDetailDisplayData(
            id: room.id,
            name: room.name,
            startDate: room.startDate,
            bookId: book.id,
            bookTitle: book.title,
            bookSubtitle: "\(book.author) · \(book.publisher) · \(book.publishedYear)",
            coverImageURL: book.coverImageURL.flatMap(URL.init(string:)),
            pageCount: book.pageCount,
            members: members,
            myMemberId: Participant.makeId(roomId: room.id, userId: AppUser.mock.id)
        )
    }()

    static let readingCoverAssetName = Book.mockCoverAssetNames[reading.bookId]
}
