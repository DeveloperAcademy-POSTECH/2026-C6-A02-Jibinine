import Foundation
import FirebaseAuth
import FirebaseFirestore

nonisolated enum HomeNotificationDestination: Equatable, Sendable {
    case room(roomId: String)
    case discussion(roomId: String, discussionId: String, page: Int)
}

@MainActor
protocol HomeNotificationService {
    func observe(userId: String) -> AsyncThrowingStream<[HomeNotification], Error>
    func markRead(userId: String, ids: [String]) async throws
    func deleteNotifications(userId: String, ids: [String]) async throws
    func destination(userId: String, notification: HomeNotificationDisplayData) async throws -> HomeNotificationDestination
}

nonisolated enum HomeNotificationError: LocalizedError {
    case unavailable
    case roomUnavailable

    var errorDescription: String? {
        switch self {
        case .unavailable: "삭제된 대화이거나 더 이상 참여 중인 방이 아니에요."
        case .roomUnavailable: "삭제된 방이거나 더 이상 참여 중인 방이 아니에요."
        }
    }
}

/// users/{uid}/notifications만 구독한다. 푸시 권한을 꺼도 알림함은 계속 동기화한다.
@MainActor
final class FirestoreHomeNotificationService: HomeNotificationService, RoomJoinPushDestinationResolving {
    private let db = Firestore.firestore()

    private func collection(_ userId: String) -> CollectionReference {
        db.collection("users").document(userId).collection("notifications")
    }

    private func requireUser(_ userId: String) throws {
        guard Auth.auth().currentUser?.uid == userId else { throw HomeNotificationError.unavailable }
    }

    func observe(userId: String) -> AsyncThrowingStream<[HomeNotification], Error> {
        AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            do { try requireUser(userId) }
            catch { continuation.finish(throwing: error); return }
            let listener = collection(userId).order(by: "createdAt", descending: true).addSnapshotListener { snapshot, error in
                if let error { continuation.finish(throwing: error); return }
                guard let snapshot else { return }
                do {
                    let values = try snapshot.documents.map { document in
                        let value = try document.data(as: HomeNotification.self)
                        guard value.id == document.documentID, value.recipientId == userId else {
                            throw HomeNotificationError.unavailable
                        }
                        return value
                    }
                    continuation.yield(values.sorted {
                        $0.createdAt == $1.createdAt ? $0.id < $1.id : $0.createdAt > $1.createdAt
                    })
                } catch { continuation.finish(throwing: error) }
            }
            continuation.onTermination = { _ in listener.remove() }
        }
    }

    func markRead(userId: String, ids: [String]) async throws {
        try requireUser(userId)
        // 삭제와 읽음이 겹치면 없어진 문서를 다시 만들지 않는다. 한 트랜잭션의 쓰기 상한도 지킨다.
        let uniqueIDs = Array(Set(ids))
        for start in stride(from: 0, to: uniqueIDs.count, by: 400) {
            let refs = uniqueIDs[start..<min(start + 400, uniqueIDs.count)].map { collection(userId).document($0) }
            _ = try await db.runTransaction { transaction, errorPointer in
                do {
                    let snapshots = try refs.map { try transaction.getDocument($0) }
                    for snapshot in snapshots where snapshot.exists {
                        transaction.updateData(["isRead": true], forDocument: snapshot.reference)
                    }
                } catch {
                    errorPointer?.pointee = error as NSError
                }
                return nil
            }
        }
    }

    /// 삭제를 요청할 때 받은 ID만 지워, 처리 중 새로 도착한 알림은 유지한다.
    func deleteNotifications(userId: String, ids: [String]) async throws {
        try requireUser(userId)
        let uniqueIDs = Array(Set(ids))
        for start in stride(from: 0, to: uniqueIDs.count, by: 400) {
            try Task.checkCancellation()
            // 여러 batch를 처리하는 중 계정이 바뀌면 다음 삭제를 진행하지 않는다.
            try requireUser(userId)
            let batch = db.batch()
            for id in uniqueIDs[start..<min(start + 400, uniqueIDs.count)] {
                batch.deleteDocument(collection(userId).document(id))
            }
            try await batch.commit()
        }
    }

    /// 푸시의 방 ID만 믿고 이동하지 않고, 현재 계정의 서버 알림과 참여 여부를 확인한다.
    func roomID(for request: RoomJoinPushRequest) async throws -> String {
        let userId = request.recipientId
        try requireUser(userId)
        let snapshot = try await collection(userId).document(request.notificationId).getDocument(source: .server)
        guard snapshot.exists else { throw HomeNotificationError.roomUnavailable }
        let notification = try snapshot.data(as: HomeNotification.self)
        guard notification.id == request.notificationId, notification.recipientId == userId,
              notification.kind == .roomJoined, notification.roomId == request.roomId else {
            throw HomeNotificationError.roomUnavailable
        }
        let target = try await destination(userId: userId, notification: HomeNotificationDisplayData(notification: notification))
        guard case .room(let roomId) = target else { throw HomeNotificationError.roomUnavailable }
        try Task.checkCancellation()
        try await markRead(userId: userId, ids: [notification.id])
        try requireUser(userId)
        return roomId
    }

    func destination(userId: String, notification: HomeNotificationDisplayData) async throws -> HomeNotificationDestination {
        try requireUser(userId)
        let unavailableError: HomeNotificationError = notification.kind == .roomJoined ? .roomUnavailable : .unavailable
        let member = try await db.collection("participants").document("\(notification.roomId)_\(userId)").getDocument(source: .server)
        guard member.get("userId") as? String == userId,
              member.get("roomId") as? String == notification.roomId else { throw unavailableError }

        if notification.kind == .roomJoined {
            let room = try await db.collection("rooms").document(notification.roomId).getDocument(source: .server)
            try requireUser(userId)
            guard room.exists else { throw HomeNotificationError.roomUnavailable }
            return .room(roomId: notification.roomId)
        }

        guard let discussionId = notification.discussionId, let bookId = notification.bookId else {
            throw HomeNotificationError.unavailable
        }
        let discussion = try await db.collection("discussions").document(discussionId).getDocument(source: .server)
        guard discussion.exists, discussion.get("isDeleting") as? Bool != true,
              discussion.get("roomId") as? String == notification.roomId,
              discussion.get("bookId") as? String == bookId,
              let page = discussion.get("page") as? Int, page > 0 else { throw HomeNotificationError.unavailable }
        try requireUser(userId)
        return .discussion(roomId: notification.roomId, discussionId: discussionId, page: page)
    }
}
