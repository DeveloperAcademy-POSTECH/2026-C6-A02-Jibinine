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

    /// 방 상세 (방 ID만 알 때) — 방 상세 화면 진입처럼 방 정보가 아직 없을 때 사용
    func loadDetail(roomId: String) async throws -> RoomDetailDisplayData {
        let room = try await PerformanceSignpost.measureLoading("RoomFetch") {
            try await roomService.fetchRoom(id: roomId)
        }
        guard room.id == roomId else { throw ServiceError.notFound }
        return try await loadDetail(room: room)
    }

    /// 방 상세 (이미 받은 방으로) — 목록 로딩에서는 fetchRooms로 받은 방을 그대로 넘겨 같은 방을 다시 조회하지 않는다
    func loadDetail(room: Room) async throws -> RoomDetailDisplayData {
        try await PerformanceSignpost.measureLoading("RoomDetailLoad") {
            try await assembleDetail(room: room)
        }
    }

    private func assembleDetail(room: Room) async throws -> RoomDetailDisplayData {
        let roomId = room.id
        async let bookResult = PerformanceSignpost.measureLoading("RoomBookFetch") {
            try await bookService.fetchBook(id: room.bookId)
        }
        async let membersResult = PerformanceSignpost.measureLoading("RoomParticipantsFetch") {
            try await roomService.fetchParticipants(roomId: roomId)
        }
        async let reviewsResult = PerformanceSignpost.measureLoading("RoomReviewsFetch") {
            try await reviewService.fetchReviews(bookId: room.bookId)
        }
        async let discussionsResult = PerformanceSignpost.measureLoading("RoomDiscussionsFetch") {
            try await roomService.fetchDiscussions(roomId: roomId)
        }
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
        let users = try await PerformanceSignpost.measureLoading("RoomUsersFetch") {
            try await userService.fetchUsers(ids: participants.map(\.userId))
        }
        let usersById = Dictionary(uniqueKeysWithValues: users.map { ($0.id, $0) })
        try Task.checkCancellation()

        return RoomDetailDisplayData(
            id: room.id,
            name: room.name,
            inviteCode: room.code,
            startDate: room.startDate,
            status: room.status,
            mode: room.mode,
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
                    nickname: usersById[participant.userId]?.nickname ?? String(localized: "알 수 없는 사용자"),
                    character: RoomCardCharacter(participantColor: participant.color),
                    currentPage: participant.currentPage,
                    finishedAt: participant.finishedAt
                )
            },
            myMemberId: me.id,
            reviews: reviews,
            discussions: Self.makeDiscussions(discussions, participants: participants, usersById: usersById),
            bookAccessibilitySubtitle: book.bibliographicAccessibilityText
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
                authorName: usersById[discussion.authorId]?.nickname ?? String(localized: "알 수 없는 사용자"),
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
    /// - 방마다 상세를 동시에 불러온다 (전체 시간 ≈ 목록 조회 + 가장 느린 방 하나)
    /// - 방 하나를 불러오지 못해도(책 문서 없음 등) 나머지 방은 보여준다.
    func loadRooms() async throws -> [RoomDetailDisplayData] {
        try await PerformanceSignpost.measureLoading("RoomListLoad") {
            let rooms = try await PerformanceSignpost.measureLoading("RoomListFetch") {
                try await roomService.fetchRooms(userId: userId)
            }
            return try await loadDetails(of: rooms)
        }
    }

    /// 생성 완료 화면을 X로 닫아도 새 방을 홈에 반영한다. 기존 방의 최근 독서 순서는 바꾸지 않는다.
    func loadNewRooms(excluding roomIds: Set<String>) async throws -> [RoomDetailDisplayData] {
        try await PerformanceSignpost.measureLoading("RoomListImport") {
            let rooms = try await PerformanceSignpost.measureLoading("RoomListFetch") {
                try await roomService.fetchRooms(userId: userId)
            }
            return try await loadDetails(of: rooms.filter { !roomIds.contains($0.id) })
        }
    }

    /// 여러 방의 상세를 동시에 불러와 원래 순서대로 돌려준다
    /// - 실패한 방은 빼고 나머지를 돌려준다 (DEBUG 콘솔에 이유 출력)
    /// - 취소(CancellationError)는 그대로 던져서 남은 작업도 함께 취소된다
    private func loadDetails(of rooms: [Room]) async throws -> [RoomDetailDisplayData] {
        // withThrowingTaskGroup: 실행할 때 정해짐. 방 개수만큼
        // 동적으로 여러 개의 비동기 작업을 동시에 실행하고, 그 과정에서 에러를 던질 수 있는 자식 작업들을 관리할 때 사용하는 구조적 동시성 API
        // async let 바인딩은 일부 테스크를 병렬로 실행하면서 다른 테스크는 서로 의존하며 순차적으로 실행해야할 때 비동기 흐름을 설계하지만,
        // 고정된 개수의 테스크를 다룰 때 적합함. 그래서 테스크 수가 많거나 동적으로 결정되는 경우 TaskGroup를 사용하는 것이 적합
        try await withThrowingTaskGroup(of: (Int, RoomDetailDisplayData?).self) { group in
            // 1. 방마다 작업 시작 (끝나는 순서는 제각각이라 원래 위치(index)를 같이 돌려준다)
            for (index, room) in rooms.enumerated() {
                group.addTask {
                    do {
                        return (index, try await loadDetail(room: room))
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch {
                        #if DEBUG
                        print("[RoomDetailLoader] 방 \(room.id)를 불러오지 못함: \(error)")
                        #endif
                        return (index, nil)
                    }
                }
            }

            // 2. 끝나는 대로 받아서 원래 자리에 넣기
            var results = [RoomDetailDisplayData?](repeating: nil, count: rooms.count)
            for try await (index, detail) in group {
                results[index] = detail
            }
            // 3. 실패한 방(nil)은 빼고 원래 순서 그대로
            return results.compactMap { $0 }
        }
    }
}
