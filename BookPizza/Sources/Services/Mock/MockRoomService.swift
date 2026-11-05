//
//  MockRoomService.swift
//  BookPizza
//
//  Created by kosoobin on 10/5/26.
//

import Foundation

/// 목업 데이터로 동작하는 RoomService. 앱 실행 중에는 변경 사항이 메모리에 유지됨
actor MockRoomService: RoomService {
    private var rooms: [String: Room]
    private var participants: [String: Participant]

    init(rooms: [Room] = Room.mocks, participants: [Participant] = Participant.mocks) {
        self.rooms = Dictionary(uniqueKeysWithValues: rooms.map { ($0.id, $0) })
        self.participants = Dictionary(uniqueKeysWithValues: participants.map { ($0.id, $0) })
    }

    // MARK: - Room

    func fetchRooms(userId: String) async throws -> [Room] {
        let roomIds = participants.values
            .filter { $0.userId == userId }
            .map(\.roomId)
        return roomIds
            .compactMap { rooms[$0] }
            .filter(\.isVisibleInList)
            .sorted { $0.startDate > $1.startDate }
    }

    func fetchRoom(id: String) async throws -> Room {
        guard let room = rooms[id], room.isVisibleInList else {
            throw ServiceError.notFound
        }
        return room
    }

    func fetchRoom(code: String) async throws -> Room {
        guard let room = rooms.values.first(where: {
            $0.code == code.uppercased() && $0.isVisibleInList
        }) else {
            throw ServiceError.notFound
        }
        return room
    }

    func createRoom(
        name: String,
        bookId: String,
        hostId: String,
        hostColor: ParticipantColor,
        mode: RoomMode
    ) async throws -> Room {
        let room = Room(
            id: UUID().uuidString,
            name: name,
            bookId: bookId,
            hostId: hostId,
            code: makeUniqueCode(),
            status: .reading,
            startDate: .now,
            mode: mode,
            endDate: nil
        )
        rooms[room.id] = room

        let host = Participant(roomId: room.id, userId: hostId, color: hostColor)
        participants[host.id] = host
        return room
    }

    func updateRoomName(roomId: String, name: String) async throws {
        guard var room = rooms[roomId] else {
            throw ServiceError.notFound
        }
        room.name = name
        rooms[roomId] = room
    }

    // MARK: - Participant

    func fetchParticipants(roomId: String) async throws -> [Participant] {
        members(of: roomId).sorted { $0.joinedAt < $1.joinedAt }
    }

    /// 프리뷰용: 지금 참여자 목록을 한 번 보내고, 실제 구독처럼 끝내지 않고 열어 둔다
    nonisolated func observeParticipants(roomId: String) -> AsyncThrowingStream<[Participant], Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do { continuation.yield(try await self.fetchParticipants(roomId: roomId)) }
                catch { continuation.finish(throwing: error) }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func joinRoom(roomId: String, userId: String, color: ParticipantColor) async throws -> Participant {
        guard rooms[roomId] != nil else {
            throw ServiceError.notFound
        }
        let currentMembers = members(of: roomId)

        guard !currentMembers.contains(where: { $0.userId == userId }) else {
            throw ServiceError.alreadyJoined
        }
        guard currentMembers.count < Room.maxMembers else {
            throw ServiceError.roomFull
        }
        guard !currentMembers.contains(where: { $0.color == color }) else {
            throw ServiceError.colorAlreadyTaken
        }

        let participant = Participant(roomId: roomId, userId: userId, color: color)
        participants[participant.id] = participant

        return participant
    }

    func leaveRoom(roomId: String, userId: String) async throws {
        let id = Participant.makeId(roomId: roomId, userId: userId)
        guard participants[id] != nil else {
            throw ServiceError.notFound
        }
        participants[id] = nil
    }

    /// 목업에는 대화 데이터가 없음 (대화 프리뷰는 RoomDetailPreviewData에서 표시 데이터로 직접 주입)
    func fetchDiscussions(roomId: String) async throws -> [Discussion] {
        []
    }

    func updateColor(roomId: String, userId: String, color: ParticipantColor) async throws {
        let id = Participant.makeId(roomId: roomId, userId: userId)
        guard var participant = participants[id] else {
            throw ServiceError.notFound
        }
        let isTaken = members(of: roomId).contains { $0.userId != userId && $0.color == color }
        guard !isTaken else {
            throw ServiceError.colorAlreadyTaken
        }
        participant.color = color
        participants[id] = participant
    }

    func updateCurrentPage(roomId: String, userId: String, page: Int) async throws {
        let id = Participant.makeId(roomId: roomId, userId: userId)
        guard var participant = participants[id] else {
            throw ServiceError.notFound
        }
        participant.currentPage = max(page, 0)
        participants[id] = participant
    }

    func finishReading(roomId: String, userId: String) async throws {
        let id = Participant.makeId(roomId: roomId, userId: userId)
        guard var participant = participants[id] else {
            throw ServiceError.notFound
        }
        guard !participant.isFinished else { return } // 이미 완독 처리됨

        participant.finishedAt = .now
        participants[id] = participant

        // 참여자 전원 완독 → 방 종료
        if members(of: roomId).allSatisfy(\.isFinished), var room = rooms[roomId] {
            room.status = .finished
            room.endDate = .now
            rooms[roomId] = room
        }
    }

    // MARK: - Private

    private func members(of roomId: String) -> [Participant] {
        participants.values.filter { $0.roomId == roomId }
    }

    /// 기존 방과 겹치지 않는 초대 코드
    private func makeUniqueCode() -> String {
        var code = Room.makeCode()
        while rooms.values.contains(where: { $0.code == code }) {
            code = Room.makeCode()
        }
        return code
    }
}
