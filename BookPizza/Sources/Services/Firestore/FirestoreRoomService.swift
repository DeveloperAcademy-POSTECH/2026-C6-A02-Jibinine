//
//  FirestoreRoomService.swift
//  BookPizza
//
//  Created by kosoobin on 10/5/26.
//

import Foundation
import FirebaseFirestore

/// Firestore로 동작하는 RoomService (rooms, participants 컬렉션)
nonisolated struct FirestoreRoomService: RoomService {
    private var db: Firestore { Firestore.firestore() }
    private var rooms: CollectionReference { db.collection(FirestoreCollection.rooms) }
    private var participants: CollectionReference { db.collection(FirestoreCollection.participants) }

    // MARK: - Room

    func fetchRooms(userId: String) async throws -> [Room] {
        // 1. 내가 참여 중인 participant 문서 → 2. 그 roomId들로 방 조회
        let myParticipants = try await participants
            .whereField("userId", isEqualTo: userId)
            .fetchModels(Participant.self)
        let roomIds = myParticipants.map(\.roomId)
        return try await rooms
            .fetchModels(Room.self, ids: roomIds)
            .sorted { $0.startDate > $1.startDate }
    }

    func fetchRoom(id: String) async throws -> Room {
        try await rooms.document(id).fetchModel(Room.self)
    }

    func fetchRoom(code: String) async throws -> Room {
        let found = try await rooms
            .whereField("code", isEqualTo: code.uppercased())
            .limit(to: 1)
            .fetchModels(Room.self)
        guard let room = found.first else {
            throw ServiceError.notFound
        }
        return room
    }

    func createRoom(name: String, bookId: String, hostId: String, hostColor: ParticipantColor) async throws -> Room {
        let roomRef = rooms.document() // Firestore가 자동으로 id 생성
        let code = try await makeUniqueCode()
        let room = Room(
            id: roomRef.documentID,
            name: name,
            bookId: bookId,
            hostId: hostId,
            code: code,
            status: .waiting,
            startDate: .now,
            endDate: nil
        )
        let host = Participant(roomId: room.id, userId: hostId, color: hostColor)

        // 방과 방장 참여 정보를 한 번에 저장 (둘 중 하나만 저장되는 상황 방지)
        let roomData = try Firestore.Encoder().encode(room)
        let hostData = try Firestore.Encoder().encode(host)
        let batch = db.batch()
        batch.setData(roomData, forDocument: roomRef)
        batch.setData(hostData, forDocument: participants.document(host.id))
        try await batch.commit()
        return room
    }

    func updateRoomName(roomId: String, name: String) async throws {
        try await rooms.document(roomId).updateData(["name": name])
    }

    // MARK: - Participant

    func fetchParticipants(roomId: String) async throws -> [Participant] {
        try await participants
            .whereField("roomId", isEqualTo: roomId)
            .fetchModels(Participant.self)
            .sorted { $0.joinedAt < $1.joinedAt }
    }

    func joinRoom(roomId: String, userId: String, color: ParticipantColor) async throws -> Participant {
        let room = try await fetchRoom(id: roomId)
        let members = try await fetchParticipants(roomId: roomId)

        guard !members.contains(where: { $0.userId == userId }) else {
            throw ServiceError.alreadyJoined
        }
        guard members.count < Room.maxMembers else {
            throw ServiceError.roomFull
        }
        guard !members.contains(where: { $0.color == color }) else {
            throw ServiceError.colorAlreadyTaken
        }

        let participant = Participant(roomId: roomId, userId: userId, color: color)
        let participantData = try Firestore.Encoder().encode(participant)
        let batch = db.batch()
        batch.setData(participantData, forDocument: participants.document(participant.id))

        // 최소 인원이 모이면 대기 → 진행 중
        if room.status == .waiting, members.count + 1 >= Room.minMembers {
            batch.updateData(["status": RoomStatus.reading.rawValue], forDocument: rooms.document(roomId))
        }
        try await batch.commit()
        return participant
    }

    func leaveRoom(roomId: String, userId: String) async throws {
        let ref = participants.document(Participant.makeId(roomId: roomId, userId: userId))
        _ = try await ref.fetchModel(Participant.self) // 참여 중이 아니면 notFound
        try await ref.delete()
    }

    func deleteAnnotations(roomId: String, authorId: String) async throws {
        let documents = try await rooms
            .document(roomId)
            .collection(FirestoreCollection.annotations)
            .whereField("authorId", isEqualTo: authorId)
            .getDocuments()
            .documents

        // batch 한 번에 최대 500개까지 → 500개씩 나눠서 삭제
        for start in stride(from: 0, to: documents.count, by: 500) {
            let batch = db.batch()
            for document in documents[start..<min(start + 500, documents.count)] {
                batch.deleteDocument(document.reference)
            }
            try await batch.commit()
        }
    }

    func updateColor(roomId: String, userId: String, color: ParticipantColor) async throws {
        let members = try await fetchParticipants(roomId: roomId)
        let isTaken = members.contains { $0.userId != userId && $0.color == color }
        guard !isTaken else {
            throw ServiceError.colorAlreadyTaken
        }
        try await participants
            .document(Participant.makeId(roomId: roomId, userId: userId))
            .updateData(["color": color.rawValue])
    }

    func updateCurrentPage(roomId: String, userId: String, page: Int) async throws {
        try await participants
            .document(Participant.makeId(roomId: roomId, userId: userId))
            .updateData(["currentPage": max(page, 0)])
    }

    func finishReading(roomId: String, userId: String) async throws {
        let ref = participants.document(Participant.makeId(roomId: roomId, userId: userId))
        let me = try await ref.fetchModel(Participant.self)
        guard !me.isFinished else { return } // 이미 완독 처리됨

        let now = Date.now
        try await ref.updateData(["finishedAt": now])

        // 참여자 전원 완독 → 방 종료
        let members = try await fetchParticipants(roomId: roomId)
        if members.allSatisfy(\.isFinished) {
            try await rooms.document(roomId).updateData([
                "status": RoomStatus.finished.rawValue,
                "endDate": now
            ])
        }
    }

    // MARK: - Private

    /// 기존 방과 겹치지 않는 초대 코드
    private func makeUniqueCode() async throws -> String {
        while true {
            let code = Room.makeCode()
            let existing = try await rooms.whereField("code", isEqualTo: code).limit(to: 1).getDocuments()
            if existing.isEmpty { return code }
        }
    }
}
