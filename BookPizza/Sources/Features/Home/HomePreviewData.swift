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
            name: "\(Book.mocks[1].title) 함께 읽기",
            bookId: Book.mocks[1].id,
            bookTitle: Book.mocks[1].title,
            bookAuthor: Book.mocks[1].author,
            bookSubtitle: Book.mocks[1].bibliographicSubtitle,
            coverImageURL: nil,
            members: [
                .init(id: "user-1", nickname: "잭키", character: .shrimp),
                .init(id: "user-2", nickname: "니야", character: .pineapple)
            ],
            status: .reading,
            overallProgress: 0.6,
            myProgress: 1,
            readingAction: .read,
            myMemberId: "user-1"
        ),
        makeLongTitleRoom()
    ]

    static let completedRooms = makeCompletedRooms(count: 6)
    static let manyCompletedRooms = makeCompletedRooms(count: 13)
    static let allRooms = rooms + completedRooms

    static func coverAssetName(for roomId: String) -> String? {
        guard let book = book(forRoomID: roomId) else { return nil }
        return Book.mockCoverAssetNames[book.id]
    }

    /// 화면에 표시한 방·참여자·진도를 같은 Mock 저장소에 넣어 상세와 설정까지 확인한다.
    static func makeServices(cards: [RoomCardDisplayData]) -> AppServices {
        let startDate = Date.mock(2026, 10, 1)
        let completionDate = Date.mock(2026, 10, 15)
        var rooms: [Room] = []
        var participants: [Participant] = []
        for card in cards {
            guard let book = book(forRoomID: card.id),
                  let hostId = card.members.first?.id else {
                preconditionFailure("홈 Preview 방의 책·참여자 정보가 필요합니다.")
            }
            rooms.append(Room(
                id: card.id, name: card.name, bookId: book.id, hostId: hostId,
                code: Room.makeCode(), status: card.status, startDate: startDate,
                mode: card.mode,
                endDate: card.status == .finished ? completionDate : nil
            ))
            let myProgress = card.myProgress ?? 0
            let otherProgress = card.members.count > 1
                ? min(max(((card.overallProgress ?? 0) * Double(card.members.count) - myProgress) / Double(card.members.count - 1), 0), 1)
                : myProgress
            for member in card.members {
                guard let character = member.character else {
                    preconditionFailure("홈 Preview 참여자에게는 토핑이 필요합니다.")
                }
                let progress = card.status == .finished ? 1 : member.id == card.myMemberId ? myProgress : otherProgress
                participants.append(Participant(
                    id: Participant.makeId(roomId: card.id, userId: member.id),
                    roomId: card.id, userId: member.id, color: character.participantColor,
                    currentPage: Int((progress * Double(book.progressPageCount)).rounded()), joinedAt: startDate,
                    finishedAt: progress == 1 ? completionDate : nil
                ))
            }
        }
        let services = AppServices.makeMock(isSignedIn: true)
        return AppServices(
            auth: services.auth, book: services.book, bookDocument: services.bookDocument,
            user: services.user,
            room: MockRoomService(rooms: rooms, participants: participants), review: services.review
        )
    }

    private static func book(forRoomID roomID: Room.ID) -> Book? {
        if let index = manyCompletedRooms.firstIndex(where: { $0.id == roomID }) {
            return Book.mocks[index % Book.mocks.count]
        }

        return switch roomID {
        case RoomCardPreviewData.reading.id, "home-preview-long-title":
            Book.mocks.first
        case "home-preview-my-finished":
            Book.mocks.indices.contains(1) ? Book.mocks[1] : Book.mocks.first
        default:
            nil
        }
    }

    private static func makeLongTitleRoom() -> RoomCardDisplayData {
        let card = RoomCardPreviewData.longTitle
        return RoomCardDisplayData(
            id: "home-preview-long-title",
            name: card.name,
            bookId: card.bookId,
            bookTitle: card.bookTitle,
            bookAuthor: card.bookAuthor,
            bookSubtitle: card.bookSubtitle,
            coverImageURL: nil,
            members: card.members,
            status: .reading,
            overallProgress: card.overallProgress,
            myProgress: card.myProgress,
            readingAction: .read,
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
                bookId: book.id,
                bookTitle: book.title,
                bookAuthor: book.author,
                bookSubtitle: book.bibliographicSubtitle,
                coverImageURL: nil,
                members: toppings.enumerated().map { memberIndex, topping in
                    .init(id: "user-\(memberIndex + 1)", nickname: "메이트 \(memberIndex + 1)", character: topping)
                },
                status: .finished,
                overallProgress: 1,
                myProgress: 1,
                readingAction: .read,
                myMemberId: "user-1"
            )
        }
    }
}
