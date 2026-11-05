//
//  RoomListPreviewData.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/12/26.
//

import Foundation

/// 목록과 목록 → 상세 이동 Preview에서만 사용하는 데이터. 실제 앱에 주입하지 않는다.
enum RoomListPreviewData {
    static let cards: [RoomCardDisplayData] = [
        RoomCardPreviewData.reading,
        RoomCardPreviewData.finished,
        longTitle
    ]

    private static let longTitle: RoomCardDisplayData = {
        let card = RoomCardPreviewData.longTitle
        return RoomCardDisplayData(
            id: "room-preview-long-title",
            name: card.name,
            bookId: card.bookId,
            bookTitle: card.bookTitle,
            bookAuthor: card.bookAuthor,
            bookSubtitle: card.bookSubtitle,
            coverImageURL: card.coverImageURL,
            members: card.members,
            status: card.status,
            mode: card.mode,
            overallProgress: card.overallProgress,
            myProgress: card.myProgress,
            readButtonTitle: card.readButtonTitle,
            myMemberId: card.myMemberId,
            hasUnreadNotifications: card.hasUnreadNotifications
        )
    }()

    /// 긴 제목 예시도 다른 방을 수정하지 않고, 자신의 ID로 Mock 저장을 검증한다.
    static func makeServices() -> AppServices {
        let participants = cards.flatMap { card -> [Participant] in
            guard let detail = detail(for: card.id) else {
                preconditionFailure("목록 Preview와 상세 Preview의 방 정보가 일치해야 합니다.")
            }
            return makeParticipants(for: detail)
        }
        return makeServices(rooms: detailSources.values.map { $0.room }, participants: participants)
    }

    /// 단독 상세 Preview도 표시 중인 참여자·토핑·진도로 저장과 중복 선택을 검증한다.
    static func makeServices(for detail: RoomDetailDisplayData) -> AppServices {
        guard let hostId = detail.members.first?.userId,
              let code = detail.inviteCode, !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            preconditionFailure("Mock 방을 만들려면 참여자와 초대 코드가 필요합니다.")
        }
        let room = Room(
            id: detail.id,
            name: detail.name,
            bookId: detail.bookId,
            hostId: hostId,
            code: code,
            status: detail.status,
            startDate: detail.startDate,
            mode: detail.mode,
            endDate: detail.endDate
        )
        return makeServices(rooms: [room], participants: makeParticipants(for: detail), reviews: detail.reviews)
    }

    private static func makeServices(
        rooms: [Room], participants: [Participant], reviews: [Review] = Review.mocks
    ) -> AppServices {
        let services = AppServices.makeMock(isSignedIn: true)
        return AppServices(
            auth: services.auth,
            book: services.book,
            bookDocument: services.bookDocument,
            user: services.user,
            room: MockRoomService(rooms: rooms, participants: participants),
            review: MockReviewService(reviews: reviews)
        )
    }

    /// 화면에 보이는 토핑·진도·완독 상태를 같은 방의 Mock 저장값으로 구성한다.
    static func makeParticipants(for detail: RoomDetailDisplayData) -> [Participant] {
        detail.members.map { member in
            guard let character = member.character else {
                preconditionFailure("Mock 참여자를 만들려면 표시 데이터에 토핑이 필요합니다.")
            }
            return Participant(
                id: member.id,
                roomId: detail.id,
                userId: member.userId,
                color: character.participantColor,
                currentPage: member.currentPage,
                joinedAt: detail.startDate,
                finishedAt: member.finishedAt
            )
        }
    }

    /// 목록 카드와 같은 방·책·참여자를 보여주는 상세 Preview 데이터.
    static func detail(for roomId: String) -> RoomDetailDisplayData? {
        guard let card = cards.first(where: { $0.id == roomId }),
              let source = detailSources[roomId],
              card.members.count == source.pages.count else { return nil }

        let members = zip(card.members, source.pages).map { member, page in
            RoomDetailDisplayData.Member(
                id: Participant.makeId(roomId: roomId, userId: member.id),
                userId: member.id,
                nickname: member.nickname,
                character: member.character,
                currentPage: page,
                finishedAt: card.status == .finished ? source.room.endDate : nil
            )
        }
        return RoomDetailDisplayData(
            id: roomId,
            name: card.name,
            inviteCode: source.room.code,
            startDate: source.room.startDate,
            status: card.status,
            mode: card.mode,
            endDate: source.room.endDate,
            bookId: source.book.id,
            bookTitle: card.bookTitle,
            bookAuthor: source.book.author,
            bookSubtitle: card.bookSubtitle,
            coverImageURL: card.coverImageURL,
            pageCount: source.book.progressPageCount,
            members: members,
            myMemberId: card.myMemberId.map { Participant.makeId(roomId: roomId, userId: $0) },
            reviews: Review.mocks,
            discussions: roomId == RoomDetailPreviewData.reading.id ? RoomDetailPreviewData.reading.discussions : []
        )
    }

    // 각 카드의 전체·개인 진도와 동일하게 마지막 읽은 페이지를 구성한다.
    private static let detailSources: [String: (room: Room, book: Book, pages: [Int])] = [
        Room.mockReading.id: (.mockReading, Book.mocks[0], [96, 48, 48, 48]),
        Room.mockFinished.id: (.mockFinished, Book.mocks[2], [200, 200, 200]),
        "room-preview-long-title": (longTitleRoom, Book.mocks[0], [240, 168, 168, 168, 168, 168])
    ]

    private static let longTitleRoom = Room(
        id: longTitle.id,
        name: longTitle.name,
        bookId: Book.mock.id,
        hostId: Room.mockReading.hostId,
        // Preview 전용 고정 값. 실제 코드 생성·입장 로직에는 사용하지 않는다.
        code: "ABC234",
        status: .reading,
        startDate: Room.mockReading.startDate,
        endDate: nil
    )
}
