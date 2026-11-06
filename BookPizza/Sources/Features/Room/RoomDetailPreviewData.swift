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
        // EPUB 쪽수가 아직 없는 목업 책은 프리뷰에서만 240쪽으로 설정한다.
        // 전체 25%, 내 진도 40%, 세 번째 참여자 45% 예시를 유지한다.
        let pageCount = book.progressPageCount > 0 ? book.progressPageCount : 240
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
            inviteCode: room.code,
            startDate: room.startDate,
            status: .reading,
            mode: room.mode,
            endDate: nil,
            bookId: book.id,
            bookTitle: book.title,
            bookAuthor: book.author,
            bookSubtitle: book.bibliographicSubtitle,
            coverImageURL: book.coverImageURL.flatMap(URL.init(string:)),
            pageCount: pageCount,
            members: members,
            myMemberId: Participant.makeId(roomId: room.id, userId: AppUser.mock.id),
            reviews: [],
            discussions: makeDiscussions(roomId: room.id)
        )
    }()

    static let readingCoverAssetName = Book.mockCoverAssetNames[reading.bookId]

    static func detail(
        for scenario: Scenario,
        discussions: [RoomDiscussionDisplayData]? = nil
    ) -> RoomDetailDisplayData {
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
            inviteCode: base.inviteCode,
            startDate: base.startDate,
            status: allFinished ? .finished : .reading,
            mode: base.mode,
            endDate: allFinished ? endDate : nil,
            bookId: base.bookId,
            bookTitle: base.bookTitle,
            bookAuthor: base.bookAuthor,
            bookSubtitle: base.bookSubtitle,
            coverImageURL: base.coverImageURL,
            pageCount: base.pageCount,
            members: members,
            myMemberId: base.myMemberId,
            reviews: reviews,
            discussions: discussions ?? base.discussions
        )
    }

    private static func makeDiscussions(roomId: String) -> [RoomDiscussionDisplayData] {
        let titles = [
            "주인공이 마지막에 내린 선택에 대해 어떻게 생각하나요?",
            "가장 기억에 남는 장면은 어디인가요?",
            "다른 결말이었다면 이야기가 어떻게 달라졌을까요?",
            "책을 읽기 전에 기대했던 이야기"
        ]
        let pages = [182, 120, 64, 1]
        let characters: [RoomCardCharacter] = [.basil, .mushroom, .tomato, .olive]
        let votes: [Int?] = [nil, 4, 0, nil]
        let comments = [20, 8, 3, 2]
        let lastCommentDates: [Date?] = [nil, .mock(2026, 1, 11), .mock(2026, 1, 10), nil]
        let discussions = titles.enumerated().map { index, title in
            RoomDiscussionDisplayData(
                id: "discussion-\(index + 1)",
                roomId: roomId,
                authorName: AppUser.mocks[index].nickname,
                authorCharacter: characters[index],
                title: title,
                page: pages[index],
                voteCount: votes[index],
                commentCount: comments[index],
                createdAt: .mock(2026, 1, 9 - index),
                lastCommentAt: lastCommentDates[index]
            )
        }
        // 댓글이 달린 예전 대화도 최근 활동순으로 올라오는 예시.
        return [discussions[2], discussions[0], discussions[3], discussions[1]]
    }
}
