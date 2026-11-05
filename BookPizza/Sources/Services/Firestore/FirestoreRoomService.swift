//
//  FirestoreRoomService.swift
//  BookPizza
//
//  Created by kosoobin on 10/5/26.
//

import Foundation
import FirebaseFirestore
import FirebaseStorage

/// Firestore로 동작하는 RoomService (rooms, participants 컬렉션)
nonisolated struct FirestoreRoomService: RoomService {
    private var db: Firestore { Firestore.firestore() }
    private var rooms: CollectionReference { db.collection(FirestoreCollection.rooms) }
    private var participants: CollectionReference { db.collection(FirestoreCollection.participants) }
    private var roomCodes: CollectionReference { db.collection(FirestoreCollection.roomCodes) }

    /// 코드가 겹쳤을 때 새 코드로 다시 시도하는 최대 횟수 (32^6 ≈ 10억 개라 사실상 1번에 끝남)
    private static let maxCodeAttempts = 5

    // MARK: - Room

    func fetchRooms(userId: String) async throws -> [Room] {
        // 1. 내가 참여 중인 participant 문서 → 2. 그 roomId들로 방 조회
        let myParticipants = try await participants
            .whereField("userId", isEqualTo: userId)
            .fetchModels(Participant.self)
        let roomIds = myParticipants.map(\.roomId)
        return try await rooms
            .fetchModels(Room.self, ids: roomIds)
            .filter(\.isVisibleInList)
            .sorted { $0.startDate > $1.startDate }
    }

    func fetchRoom(id: String) async throws -> Room {
        let room = try await rooms.document(id).fetchModel(Room.self)
        guard room.isVisibleInList else { throw ServiceError.notFound }
        return room
    }

    func fetchRoom(code: String) async throws -> Room {
        let found = try await rooms
            .whereField("code", isEqualTo: code.uppercased())
            .limit(to: 1)
            .fetchModels(Room.self)
        guard let room = found.first, room.isVisibleInList else {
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
        let roomId = rooms.document().documentID // Firestore가 자동으로 id 생성
        let host = Participant(roomId: roomId, userId: hostId, color: hostColor)

        // 코드가 이미 쓰이고 있으면 새 코드로 다시 시도
        for _ in 0..<Self.maxCodeAttempts {
            let room = Room(
                id: roomId,
                name: name,
                bookId: bookId,
                hostId: hostId,
                code: Room.makeCode(),
                status: .reading,
                startDate: .now,
                mode: mode,
                endDate: nil,
                isVisible: true
            )
            if try await saveRoomReservingCode(room, host: host) {
                return room
            }
        }
        throw CodeReservationError.tooManyCollisions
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

    func observeParticipants(roomId: String) -> AsyncThrowingStream<[Participant], Error> {
        // 최신 값 하나만 남긴다: 화면이 처리하기 전에 여러 번 바뀌면 마지막 상태만 받으면 된다
        AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let listener = participants
                .whereField("roomId", isEqualTo: roomId)
                .addSnapshotListener { snapshot, error in
                    if let error { continuation.finish(throwing: error); return }
                    // 기기 캐시에서 먼저 온 값은 건너뛴다: 방금 들어온 멤버가 빠진 옛 목록일 수 있어서 (나간 사람으로 오해)
                    guard let snapshot, !snapshot.metadata.isFromCache else { return }
                    do {
                        let members = try snapshot.documents
                            .map { try $0.data(as: Participant.self) }
                            .sorted { $0.joinedAt < $1.joinedAt }
                        continuation.yield(members)
                    } catch {
                        continuation.finish(throwing: error)
                    }
                }
            // 구독하던 쪽이 끝나면(화면을 떠나 task 취소) Firestore 구독도 해제 → 그 뒤로는 읽기 비용 없음
            continuation.onTermination = { _ in listener.remove() }
        }
    }

    func fetchDiscussions(roomId: String) async throws -> [Discussion] {
        // 보안 규칙상 방 참여자만 읽을 수 있고, roomId 조건이 꼭 있어야 목록 조회가 허용됨
        try await db.collection(FirestoreCollection.discussions)
            .whereField("roomId", isEqualTo: roomId)
            .fetchModels(Discussion.self)
            .filter { !$0.isDeleting } // 삭제 중인 대화는 숨김
    }

    func joinRoom(roomId: String, userId: String, color: ParticipantColor) async throws -> Participant {
        let room = try await fetchRoom(id: roomId) // 없는 방이면 notFound
        let members = try await fetchParticipants(roomId: roomId)
        
        guard room.status != .finished else {
            throw ServiceError.notFound   // 완독한 방은 입장 불가 (에러 종류는 아래 참고)
        }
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
        try await participants.document(participant.id).setData(participantData)
        
        return participant
    }

    func leaveRoom(roomId: String, userId: String) async throws {
        let ref = participants.document(Participant.makeId(roomId: roomId, userId: userId))
        _ = try await ref.fetchModel(Participant.self) // 참여 중이 아니면 notFound
        // 보안 규칙상 참여자만 지울 수 있어서, 참여 정보보다 내 콘텐츠를 먼저 지운다
        try await deleteAnnotations(roomId: roomId, authorId: userId)
        try await deleteDiscussions(roomId: roomId, authorId: userId)
        try await deleteComments(roomId: roomId, authorId: userId)
        try await ref.delete()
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

    // MARK: - Private: 방 나가기 때 내 콘텐츠 삭제

    /// 내 메모 삭제. 사진·음성 메모는 Storage 파일을 먼저 지운다 (문서가 남아 있어야 실패해도 다시 시도 가능)
    private func deleteAnnotations(roomId: String, authorId: String) async throws {
        let documents = try await db.collection(FirestoreCollection.annotations)
            .whereField("roomId", isEqualTo: roomId)
            .whereField("authorId", isEqualTo: authorId)
            .getDocuments() // 서버에 요청
            .documents // 문서 배열 꺼내기

        for document in documents {
            guard let attachment = document.data()["attachment"] as? [String: Any],
                  let path = attachment["storagePath"] as? String else { continue }
            do {
                try await Storage.storage().reference(withPath: path).delete()
            } catch {
                // 이미 지워진 파일이면 그대로 진행 (읽기 화면의 미디어 삭제와 같은 처리)
                guard (error as NSError).code == StorageErrorCode.objectNotFound.rawValue else { throw error }
            }
        }
        try await deleteDocuments(documents.map(\.reference))
    }

    /// 내가 연 대화 삭제. 읽기 화면과 같은 순서: 삭제 잠금 → 거기 달린 댓글(다른 사람 것 포함) → 대화
    private func deleteDiscussions(roomId: String, authorId: String) async throws {
        let discussions = try await db.collection(FirestoreCollection.discussions)
            .whereField("roomId", isEqualTo: roomId)
            .whereField("authorId", isEqualTo: authorId)
            .getDocuments()
            .documents

        for discussion in discussions {
            try await discussion.reference.updateData([ // 삭제 잠금 -> 지우는 동안 다른 사람이 새 댓글 못 달도록
                "isDeleting": true,
                "updatedAt": FieldValue.serverTimestamp()
            ])
            let comments = try await db.collection(FirestoreCollection.discussionComments) // 이 대화의 댓글 찾기
                .whereField("roomId", isEqualTo: roomId)
                .whereField("discussionId", isEqualTo: discussion.documentID)
                .getDocuments()
                .documents
            try await deleteDocuments(comments.map(\.reference)) // 지우기
            try await discussion.reference.delete() // 대화 지우기
        }
    }

    /// 다른 사람 대화에 내가 단 댓글 삭제. 대화의 댓글 수도 1씩 줄인다 (삭제 중인 대화는 그대로 둠)
    private func deleteComments(roomId: String, authorId: String) async throws {
        let comments = try await db.collection(FirestoreCollection.discussionComments)
            .whereField("roomId", isEqualTo: roomId)
            .whereField("authorId", isEqualTo: authorId)
            .getDocuments()
            .documents

        for comment in comments {
            let batch = db.batch()
            batch.deleteDocument(comment.reference) // 댓글 삭제
            if let discussionId = comment.data()["discussionId"] as? String {
                let parent = try await db.collection(FirestoreCollection.discussions).document(discussionId).getDocument()
                if parent.exists,
                   parent.data()?["isDeleting"] as? Bool == false,
                   (parent.data()?["commentCount"] as? Int ?? 0) > 0 {
                    batch.updateData(["commentCount": FieldValue.increment(Int64(-1))], forDocument: parent.reference)
                }
            }
            try await batch.commit()
        }
    }

    /// 문서 여러 개 삭제 (batch 한 번에 최대 500개라서 500개씩 나눠서)
    private func deleteDocuments(_ references: [DocumentReference]) async throws {
        for start in stride(from: 0, to: references.count, by: 500) {
            let batch = db.batch() // 모아서 한 번에 보냄
            for reference in references[start..<min(start + 500, references.count)] {
                batch.deleteDocument(reference)
            }
            try await batch.commit()
        }
    }

    // MARK: - Private

    private enum CodeReservationError: Error {
        /// maxCodeAttempts번 모두 이미 쓰인 코드가 나옴
        case tooManyCollisions
    }

    /// 코드 예약(roomCodes/{code}) + 방 + 방장 참여 정보를 트랜잭션 하나로 저장
    /// - Returns: 저장했으면 true, 코드가 이미 예약돼 있으면 false (아무것도 저장 안 함)
    /// - 트랜잭션: "읽고 → 확인하고 → 쓰기"를 한 덩어리로 처리. 그 사이 다른 사람이 같은 코드를 예약하면
    ///   Firestore가 이 트랜잭션을 처음부터 다시 실행하므로, 두 방이 같은 코드를 갖는 일이 없음
    private func saveRoomReservingCode(_ room: Room, host: Participant) async throws -> Bool {
        let codeRef = roomCodes.document(room.code)
        let roomRef = rooms.document(room.id)
        let hostRef = participants.document(host.id)
        let roomData = try Firestore.Encoder().encode(room)
        let hostData = try Firestore.Encoder().encode(host)
        let roomId = room.id

        // 이 클로저는 충돌 시 여러 번 실행될 수 있음 → 바깥 상태를 바꾸지 않고 결과만 돌려줌
        let result = try await db.runTransaction { transaction, errorPointer -> Any? in
            do {
                // 1. 읽기 (트랜잭션에서는 읽기가 쓰기보다 먼저 와야 함)
                let codeSnapshot = try transaction.getDocument(codeRef)
                guard !codeSnapshot.exists else { return false }

                // 2. 쓰기: 셋 다 저장되거나, 하나도 저장되지 않음
                transaction.setData(["roomId": roomId], forDocument: codeRef)
                transaction.setData(roomData, forDocument: roomRef)
                transaction.setData(hostData, forDocument: hostRef)
                return true
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
        return result as? Bool ?? false
    }
}
