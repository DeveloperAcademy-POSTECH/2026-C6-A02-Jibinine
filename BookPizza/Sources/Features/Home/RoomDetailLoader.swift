//
//  RoomDetailLoader.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

import Foundation
import os

/// 주입받은 서비스 결과를 기존 방 상세의 표시 정보로 조합한다.
/// 홈에서는 Mock으로 사용하고, 실제 서비스 주입은 팀의 Firebase 연결 단계에서 진행한다.
nonisolated struct RoomDetailLoader: Sendable {
    let userId: String
    let roomService: any RoomService
    let bookService: any BookService
    let userService: any UserService
    let reviewService: any ReviewService

    func loadDetail(roomId: String) async throws -> RoomDetailDisplayData {
        // Instruments: 방 하나의 상세 로딩 구간 (방마다 따로 보이도록 id 부여)
        let signposter = PerformanceSignpost.signposter
        let signpostID = signposter.makeSignpostID()
        let signpostState = signposter.beginInterval("loadDetail", id: signpostID, "room \(roomId, privacy: .public)")
        defer { signposter.endInterval("loadDetail", signpostState) }

        let room = try await roomService.fetchRoom(id: roomId)
        guard room.id == roomId else { throw ServiceError.notFound }

        async let bookResult = bookService.fetchBook(id: room.bookId)
        async let membersResult = roomService.fetchParticipants(roomId: roomId)
        async let reviewsResult = reviewService.fetchReviews(bookId: room.bookId)
        async let discussionsResult = roomService.fetchDiscussions(roomId: roomId)
        let (book, members, reviews) = try await (bookResult, membersResult, reviewsResult)
        // 대화 미리보기는 부가 정보라서 실패해도 방 상세는 보여준다
        let discussions: [Discussion]
        do {
            discussions = try await discussionsResult
        } catch {
            #if DEBUG
            print("[RoomDetailLoader] 방 \(roomId) 대화를 불러오지 못함: \(error)")
            #endif
            discussions = []
        }
        let participants = members.filter { $0.roomId == roomId }.sorted {
            $0.joinedAt == $1.joinedAt ? $0.userId < $1.userId : $0.joinedAt < $1.joinedAt
        }
        guard let me = participants.first(where: { $0.userId == userId }) else {
            throw ServiceError.notFound
        }
        let users = try await userService.fetchUsers(ids: participants.map(\.userId))
        let usersById = Dictionary(uniqueKeysWithValues: users.map { ($0.id, $0) })
        try Task.checkCancellation()

        return RoomDetailDisplayData(
            id: room.id,
            name: room.name,
            inviteCode: room.code,
            startDate: room.startDate,
            status: room.status,
            endDate: room.endDate,
            bookId: book.id,
            bookTitle: book.title,
            bookAuthor: book.author,
            bookSubtitle: book.bibliographicSubtitle,
            coverImageURL: book.coverImageURL.flatMap(URL.init(string:)),
            pageCount: book.progressPageCount,
            members: participants.map { participant in
                RoomDetailDisplayData.Member(
                    id: participant.id,
                    userId: participant.userId,
                    nickname: usersById[participant.userId]?.nickname ?? "알 수 없는 사용자",
                    character: RoomCardCharacter(participantColor: participant.color),
                    currentPage: participant.currentPage,
                    finishedAt: participant.finishedAt
                )
            },
            myMemberId: me.id,
            reviews: reviews,
            discussions: Self.makeDiscussions(discussions, participants: participants, usersById: usersById)
        )
    }

    /// 대화의 장 전체보기: 이 방의 대화 전체 (최근 활동순)
    func loadDiscussions(roomId: String) async throws -> [RoomDiscussionDisplayData] {
        async let discussionsResult = roomService.fetchDiscussions(roomId: roomId)
        async let membersResult = roomService.fetchParticipants(roomId: roomId)
        let (discussions, members) = try await (discussionsResult, membersResult)
        let participants = members.filter { $0.roomId == roomId }
        let users = try await userService.fetchUsers(ids: participants.map(\.userId))
        let usersById = Dictionary(uniqueKeysWithValues: users.map { ($0.id, $0) })
        try Task.checkCancellation()
        return Self.makeDiscussions(discussions, participants: participants, usersById: usersById)
            .sortedByRecentActivity()
    }

    /// 대화 → 표시 정보. 작성자의 닉네임·캐릭터는 지금 참여자 정보로 채운다 (방을 나간 사람은 알 수 없음)
    private static func makeDiscussions(
        _ discussions: [Discussion],
        participants: [Participant],
        usersById: [String: AppUser]
    ) -> [RoomDiscussionDisplayData] {
        discussions.map { discussion in
            let author = participants.first { $0.userId == discussion.authorId }
            return RoomDiscussionDisplayData(
                id: discussion.id,
                roomId: discussion.roomId,
                authorName: usersById[discussion.authorId]?.nickname ?? "알 수 없는 사용자",
                authorCharacter: author.flatMap { RoomCardCharacter(participantColor: $0.color) },
                title: discussion.title,
                page: discussion.page,
                voteCount: discussion.options.isEmpty ? nil : discussion.totalVotes,
                commentCount: discussion.commentCount,
                createdAt: discussion.createdAt,
                lastCommentAt: discussion.lastCommentAt,
                body: discussion.body
            )
        }
    }

    /// 내가 참여한 방 전체 (fetchRooms 순서: 시작일 최신순)
    /// 방 하나를 불러오지 못해도(책 문서 없음 등) 나머지 방은 보여준다.
    func loadRooms() async throws -> [RoomDetailDisplayData] {
        // Instruments: 방 목록 전체 로딩 구간 / DEBUG 콘솔: 걸린 시간
        let signposter = PerformanceSignpost.signposter
        let signpostState = signposter.beginInterval("loadRooms")
        defer { signposter.endInterval("loadRooms", signpostState) }
        #if DEBUG
        let startedAt = ContinuousClock.now
        #endif

        let fetchRoomsState = signposter.beginInterval("fetchRooms")
        let rooms = try await roomService.fetchRooms(userId: userId)
        signposter.endInterval("fetchRooms", fetchRoomsState)

        var details: [RoomDetailDisplayData] = []
        for room in rooms {
            try Task.checkCancellation()
            do {
                details.append(try await loadDetail(roomId: room.id))
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                #if DEBUG
                print("[RoomDetailLoader] 방 \(room.id)를 불러오지 못함: \(error)")
                #endif
            }
        }
        #if DEBUG
        print("[RoomDetailLoader] 방 \(details.count)/\(rooms.count)개 로딩: \(ContinuousClock.now - startedAt)")
        #endif
        return details
    }

    /// 생성 완료 화면을 X로 닫아도 새 방을 홈에 반영한다. 기존 방의 최근 독서 순서는 바꾸지 않는다.
    func loadNewRooms(excluding roomIds: Set<String>) async throws -> [RoomDetailDisplayData] {
        let rooms = try await roomService.fetchRooms(userId: userId)
        var details: [RoomDetailDisplayData] = []
        for room in rooms where !roomIds.contains(room.id) {
            details.append(try await loadDetail(roomId: room.id))
        }
        return details
    }
}
