//
//  RoomDetailPreviewData.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/15/26.
//

import Foundation

/// 상세 Preview 전용 데이터. 실제 앱의 기본 데이터로 사용하지 않는다.
enum RoomDetailPreviewData {
    enum Scenario: String, CaseIterable, Identifiable {
        case reading = "읽는 중"
        case personallyFinished = "나만 완독 · 리뷰 전"
        case personallyReviewed = "나만 완독 · 리뷰 완료"
        case allFinished = "전원 완독 · 리뷰 전"
        case allReviewed = "전원 완독 · 리뷰 완료"

        var id: Self { self }
    }

    static let reading: RoomDetailDisplayData = {
        let room = Room.mockReading
        let book = Book.mock
        // book-1은 240쪽: 전체 25%, 내 진도 40%, 세 번째 참여자 45%.
        let currentPages = [96, 48, 108, 24, 36, 48]
        let members = zip(AppUser.mocks, RoomCardCharacter.allCases).enumerated().map { index, entry in
            let (user, character) = entry
            return RoomDetailDisplayData.Member(
                id: Participant.makeId(roomId: room.id, userId: user.id),
                userId: user.id,
                nickname: user.nickname,
                character: character,
                currentPage: currentPages[index],
                finishedAt: nil
            )
        }
        return RoomDetailDisplayData(
            id: room.id,
            name: room.name,
            startDate: room.startDate,
            status: .reading,
            endDate: nil,
            bookId: book.id,
            bookTitle: book.title,
            bookSubtitle: "\(book.author) · \(book.publisher) · \(book.publishedYear)",
            coverImageURL: book.coverImageURL.flatMap(URL.init(string:)),
            pageCount: book.pageCount,
            members: members,
            myMemberId: Participant.makeId(roomId: room.id, userId: AppUser.mock.id),
            reviews: []
        )
    }()

    static let readingCoverAssetName = Book.mockCoverAssetNames[reading.bookId]

    static func detail(for scenario: Scenario) -> RoomDetailDisplayData {
        let base = reading
        let allFinished = scenario == .allFinished || scenario == .allReviewed
        let reviewed = scenario == .personallyReviewed || scenario == .allReviewed
        let endDate = Date.mock(2026, 1, 10)
        let members = base.members.map { member in
            let finished = allFinished || (scenario != .reading && member.id == base.myMemberId)
            return RoomDetailDisplayData.Member(
                id: member.id,
                userId: member.userId,
                nickname: member.nickname,
                character: member.character,
                currentPage: finished ? base.pageCount : member.currentPage,
                finishedAt: finished ? endDate : nil
            )
        }
        // 같은 책을 다른 방에서 평가해도 리뷰 작성 완료로 처리하는 예시.
        let reviews: [Review] = reviewed ? [
            Review(
                id: "detail-preview-review",
                userId: AppUser.mock.id,
                bookId: base.bookId,
                roomId: "another-room",
                rating: 4.5,
                content: "함께 읽으며 새로운 이야기를 발견했어요.",
                createdAt: endDate
            )
        ] : []
        return RoomDetailDisplayData(
            id: base.id,
            name: base.name,
            startDate: base.startDate,
            status: allFinished ? .finished : .reading,
            endDate: allFinished ? endDate : nil,
            bookId: base.bookId,
            bookTitle: base.bookTitle,
            bookSubtitle: base.bookSubtitle,
            coverImageURL: base.coverImageURL,
            pageCount: base.pageCount,
            members: members,
            myMemberId: base.myMemberId,
            reviews: reviews
        )
    }
}
