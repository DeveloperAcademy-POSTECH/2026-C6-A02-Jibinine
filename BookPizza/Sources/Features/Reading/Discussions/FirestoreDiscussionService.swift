import Combine
import FirebaseAuth
import FirebaseFirestore
import Foundation

/// 대화는 discussions, 댓글은 discussionComments에 저장한다.
/// 투표는 대화 문서 안의 uid별 선택을 트랜잭션으로 교체해 중복 투표와 동시 덮어쓰기를 막는다.
@MainActor
final class FirestoreDiscussionService: ReadingDiscussionService {
    private var database: Firestore { Firestore.firestore() }

    func observe(scope: AnnotationScope, viewerID: String,
                 onChange: @escaping @MainActor (Result<[Discussion], Error>) -> Void) -> AnyCancellable {
        do { try Self.requireUser(viewerID) }
        catch { onChange(.failure(error)); return AnyCancellable {} }
        guard !scope.pageKeys.isEmpty, scope.pageKeys.count <= 2 else {
            onChange(.success([])); return AnyCancellable {}
        }
        let listener = database.collection("discussions")
            .whereField("roomId", isEqualTo: scope.roomId)
            .whereField("pageKey", in: scope.pageKeys)
            .addSnapshotListener { snapshot, error in
                Task { @MainActor in
                    do {
                        try Self.requireUser(viewerID)
                        if let error { throw error }
                        let values = try (snapshot?.documents ?? []).compactMap { document -> Discussion? in
                            let value = try document.data(as: Discussion.self, with: .estimate)
                            return value.id == document.documentID ? value : nil
                        }
                        onChange(.success(values.filter {
                            $0.roomId == scope.roomId && $0.bookId == scope.bookId
                                && $0.editionID == scope.editionID && scope.pageKeys.contains($0.pageKey)
                                && !$0.isDeleting && $0.isValid
                        }))
                    } catch { onChange(.failure(error)) }
                }
            }
        return AnyCancellable { listener.remove() }
    }

    func observeMembers(roomID: String, viewerID: String,
                        onChange: @escaping @MainActor (Result<[String: ReadingDiscussionMember], Error>) -> Void) -> AnyCancellable {
        do { try Self.requireUser(viewerID) }
        catch { onChange(.failure(error)); return AnyCancellable {} }
        let observation = DiscussionMemberObservation(database: database, roomID: roomID,
                                                      viewerID: viewerID, onChange: onChange)
        observation.start()
        return AnyCancellable { Task { @MainActor in observation.stop() } }
    }

    func observeComments(discussionID: String, roomID: String, viewerID: String,
                         onChange: @escaping @MainActor (Result<[DiscussionComment], Error>) -> Void) -> AnyCancellable {
        do { try Self.requireUser(viewerID) }
        catch { onChange(.failure(error)); return AnyCancellable {} }
        let listener = database.collection("discussionComments")
            .whereField("roomId", isEqualTo: roomID)
            .whereField("discussionId", isEqualTo: discussionID)
            .addSnapshotListener { snapshot, error in
                Task { @MainActor in
                    do {
                        try Self.requireUser(viewerID)
                        if let error { throw error }
                        let comments = try (snapshot?.documents ?? []).compactMap { document -> DiscussionComment? in
                            let value = try document.data(as: DiscussionComment.self, with: .estimate)
                            return value.id == document.documentID ? value : nil
                        }
                        onChange(.success(comments.filter {
                            $0.discussionId == discussionID && $0.roomId == roomID
                        }.sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }))
                    } catch { onChange(.failure(error)) }
                }
            }
        return AnyCancellable { listener.remove() }
    }

    func create(_ discussion: Discussion, actorID: String) async throws {
        try Self.requireUser(actorID)
        guard discussion.authorId == actorID, discussion.isValid, discussion.votes.isEmpty,
              discussion.commentCount == 0, !discussion.isDeleting else { throw ReadingDiscussionError.invalidData }
        let db = database
        let reference = db.collection("discussions").document(discussion.id)
        var data = try Firestore.Encoder().encode(discussion)
        data["createdAt"] = FieldValue.serverTimestamp()
        data["updatedAt"] = FieldValue.serverTimestamp()
        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                try Self.requireMember(transaction, database: db, roomID: discussion.roomId, actorID: actorID)
                let room = try transaction.getDocument(db.collection("rooms").document(discussion.roomId))
                let original = try transaction.getDocument(reference)
                guard room.data()?["bookId"] as? String == discussion.bookId, !original.exists else {
                    throw ReadingDiscussionError.invalidData
                }
                transaction.setData(data, forDocument: reference)
                return nil
            } catch { errorPointer?.pointee = error as NSError; return nil }
        }
    }

    func update(_ discussion: Discussion, actorID: String) async throws {
        guard discussion.isValid else { throw ReadingDiscussionError.invalidData }
        try await change(discussion, actorID: actorID) { original in
            guard original.authorId == actorID else { throw ReadingDiscussionError.notOwner }
            guard !original.hasVotes || original.options == discussion.options else {
                throw ReadingDiscussionError.pollLocked
            }
            return ["title": discussion.title, "body": discussion.body,
                    "options": try discussion.options.map { try Firestore.Encoder().encode($0) },
                    "updatedAt": FieldValue.serverTimestamp()]
        }
    }

    /// 좌표만 갱신해 이동 중 추가된 댓글·투표·본문을 이전 값으로 덮어쓰지 않는다.
    func move(_ discussion: Discussion, x: Double, y: Double, actorID: String) async throws {
        guard x.isFinite, y.isFinite, (0...1).contains(x), (0...1).contains(y) else {
            throw ReadingDiscussionError.invalidData
        }
        try await change(discussion, actorID: actorID) { original in
            guard original.authorId == actorID else { throw ReadingDiscussionError.notOwner }
            guard original.bookId == discussion.bookId, original.editionID == discussion.editionID,
                  original.pageKey == discussion.pageKey, original.page == discussion.page else {
                throw ReadingDiscussionError.unavailable
            }
            return ["x": x, "y": y, "updatedAt": FieldValue.serverTimestamp()]
        }
    }

    func vote(in discussion: Discussion, optionID: String, actorID: String) async throws {
        try await change(discussion, actorID: actorID) { original in
            guard original.options.contains(where: { $0.id == optionID }) else {
                throw ReadingDiscussionError.invalidData
            }
            var votes = original.votes
            votes[actorID] = optionID
            return ["votes": votes, "updatedAt": FieldValue.serverTimestamp()]
        }
    }

    func addComment(_ comment: DiscussionComment, actorID: String) async throws {
        try Self.requireUser(actorID)
        guard comment.authorId == actorID,
              !comment.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ReadingDiscussionError.invalidData
        }
        let db = database
        let parent = db.collection("discussions").document(comment.discussionId)
        let reference = db.collection("discussionComments").document(comment.id)
        var data = try Firestore.Encoder().encode(comment)
        data["createdAt"] = FieldValue.serverTimestamp()
        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                try Self.requireMember(transaction, database: db, roomID: comment.roomId, actorID: actorID)
                let original = try Self.read(transaction, reference: parent, roomID: comment.roomId)
                let existing = try transaction.getDocument(reference)
                guard !existing.exists else { return nil }
                transaction.setData(data, forDocument: reference)
                transaction.updateData(["commentCount": original.commentCount + 1,
                                        "lastCommentAt": FieldValue.serverTimestamp()], forDocument: parent)
                return nil
            } catch { errorPointer?.pointee = error as NSError; return nil }
        }
    }

    func delete(_ discussion: Discussion, actorID: String) async throws {
        // 먼저 삭제 잠금을 건다. 댓글 작성/투표 트랜잭션도 같은 문서를 읽으므로 삭제와 경합하지 않는다.
        try await change(discussion, actorID: actorID, allowsDeleting: true) { original in
            guard original.authorId == actorID else { throw ReadingDiscussionError.notOwner }
            return ["isDeleting": true, "updatedAt": FieldValue.serverTimestamp()]
        }
        let db = database
        while true {
            try Self.requireUser(actorID)
            let comments = try await db.collection("discussionComments")
                .whereField("roomId", isEqualTo: discussion.roomId)
                .whereField("discussionId", isEqualTo: discussion.id).limit(to: 400).getDocuments()
            if comments.isEmpty { break }
            let batch = db.batch()
            for comment in comments.documents { batch.deleteDocument(comment.reference) }
            try await batch.commit()
        }
        try await db.collection("discussions").document(discussion.id).delete()
    }

    func deleteComment(_ comment: DiscussionComment, actorID: String) async throws {
        try Self.requireUser(actorID)
        let db = database
        let parent = db.collection("discussions").document(comment.discussionId)
        let reference = db.collection("discussionComments").document(comment.id)
        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                try Self.requireMember(transaction, database: db, roomID: comment.roomId, actorID: actorID)
                let discussion = try Self.read(transaction, reference: parent, roomID: comment.roomId)
                let snapshot = try transaction.getDocument(reference)
                // 다른 기기에서 이미 삭제했다면 댓글 수를 또 줄이지 않는다.
                guard snapshot.exists else { return nil }
                let original = try snapshot.data(as: DiscussionComment.self)
                guard original.id == comment.id, original.roomId == comment.roomId,
                      original.discussionId == comment.discussionId else { throw ReadingDiscussionError.unavailable }
                guard original.authorId == actorID else { throw ReadingDiscussionError.notOwner }
                guard discussion.commentCount > 0 else { throw ReadingDiscussionError.invalidData }
                transaction.deleteDocument(reference)
                transaction.updateData(["commentCount": discussion.commentCount - 1], forDocument: parent)
                return nil
            } catch { errorPointer?.pointee = error as NSError; return nil }
        }
    }

    func submitReport(_ report: DiscussionReport, actorID: String) async throws {
        try Self.requireUser(actorID)
        guard report.reporterId == actorID, report.isValid else { throw ReadingDiscussionError.invalidReport }
        let db = database
        let parent = db.collection("discussions").document(report.discussionId)
        let reference = db.collection("reports").document(report.id)
        var data = try Firestore.Encoder().encode(report)
        data["createdAt"] = FieldValue.serverTimestamp()
        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                try Self.requireMember(transaction, database: db, roomID: report.roomId, actorID: actorID)
                let discussion = try Self.read(transaction, reference: parent, roomID: report.roomId)
                guard discussion.bookId == report.bookId else { throw ReadingDiscussionError.invalidReport }
                switch report.targetKind {
                case .discussion:
                    guard report.targetId == discussion.id, report.targetAuthorId == discussion.authorId else {
                        throw ReadingDiscussionError.invalidReport
                    }
                case .comment:
                    let target = try transaction.getDocument(db.collection("discussionComments").document(report.targetId))
                    guard target.exists else { throw ReadingDiscussionError.unavailable }
                    let comment = try target.data(as: DiscussionComment.self)
                    guard comment.id == report.targetId, comment.discussionId == report.discussionId,
                          comment.roomId == report.roomId, comment.authorId == report.targetAuthorId else {
                        throw ReadingDiscussionError.invalidReport
                    }
                }
                // 신고 접수만 저장한다. 원문·댓글 수·알림 컬렉션은 변경하지 않는다.
                transaction.setData(data, forDocument: reference)
                return nil
            } catch { errorPointer?.pointee = error as NSError; return nil }
        }
    }

    private func change(_ discussion: Discussion, actorID: String, allowsDeleting: Bool = false,
                        fields: @escaping (Discussion) throws -> [String: Any]) async throws {
        try Self.requireUser(actorID)
        let db = database
        let reference = db.collection("discussions").document(discussion.id)
        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                try Self.requireMember(transaction, database: db, roomID: discussion.roomId, actorID: actorID)
                let original = try Self.read(transaction, reference: reference, roomID: discussion.roomId,
                                             allowsDeleting: allowsDeleting)
                transaction.updateData(try fields(original), forDocument: reference)
                return nil
            } catch { errorPointer?.pointee = error as NSError; return nil }
        }
    }

    nonisolated private static func requireUser(_ id: String) throws {
        guard !id.isEmpty, Auth.auth().currentUser?.uid == id else { throw ReadingDiscussionError.loginRequired }
    }

    nonisolated private static func requireMember(_ transaction: Transaction, database: Firestore,
                                                 roomID: String, actorID: String) throws {
        try requireUser(actorID)
        let reference = database.collection("participants").document(Participant.makeId(roomId: roomID, userId: actorID))
        let snapshot = try transaction.getDocument(reference)
        guard let data = snapshot.data(), data["userId"] as? String == actorID,
              data["roomId"] as? String == roomID else { throw ReadingDiscussionError.notParticipant }
    }

    nonisolated private static func read(_ transaction: Transaction, reference: DocumentReference,
                                        roomID: String, allowsDeleting: Bool = false) throws -> Discussion {
        let snapshot = try transaction.getDocument(reference)
        guard snapshot.exists else { throw ReadingDiscussionError.unavailable }
        let value = try snapshot.data(as: Discussion.self)
        guard value.id == reference.documentID, value.roomId == roomID, value.isValid,
              allowsDeleting || !value.isDeleting else { throw ReadingDiscussionError.unavailable }
        return value
    }
}

/// 참여자 색과 users의 닉네임을 각각 실시간 구독한다. 방에서 나간 사람의 구독은 해제한다.
@MainActor
private final class DiscussionMemberObservation {
    let database: Firestore
    let roomID: String
    let viewerID: String
    let onChange: @MainActor (Result<[String: ReadingDiscussionMember], Error>) -> Void
    var listener: ListenerRegistration?
    var userListeners: [String: ListenerRegistration] = [:]
    var members: [String: ReadingDiscussionMember] = [:]
    var active = true

    init(database: Firestore, roomID: String, viewerID: String,
         onChange: @escaping @MainActor (Result<[String: ReadingDiscussionMember], Error>) -> Void) {
        self.database = database; self.roomID = roomID; self.viewerID = viewerID; self.onChange = onChange
    }

    func start() {
        listener = database.collection("participants").whereField("roomId", isEqualTo: roomID)
            .addSnapshotListener { [weak self] snapshot, error in
                Task { @MainActor [weak self] in
                    guard let self, self.active else { return }
                    if let error { self.onChange(.failure(error)); return }
                    guard Auth.auth().currentUser?.uid == self.viewerID else {
                        self.onChange(.failure(ReadingDiscussionError.loginRequired)); return
                    }
                    do {
                        let values = try (snapshot?.documents ?? []).compactMap { document -> Participant? in
                            let value = try document.data(as: Participant.self)
                            guard value.roomId == self.roomID, value.id == document.documentID,
                                  value.id == Participant.makeId(roomId: self.roomID, userId: value.userId) else { return nil }
                            return value
                        }
                        let ids = Set(values.map(\.userId))
                        for id in Array(self.userListeners.keys) where !ids.contains(id) {
                            self.userListeners.removeValue(forKey: id)?.remove()
                            self.members[id] = nil
                        }
                        for value in values {
                            self.members[value.userId] = ReadingDiscussionMember(participant: value,
                                                                                  user: self.members[value.userId]?.user)
                            self.observeUser(value.userId)
                        }
                        self.onChange(.success(self.members))
                    } catch { self.onChange(.failure(error)) }
                }
            }
    }

    func observeUser(_ id: String) {
        guard userListeners[id] == nil else { return }
        userListeners[id] = database.collection("users").document(id).addSnapshotListener { [weak self] snapshot, error in
            Task { @MainActor [weak self] in
                guard let self, self.active, let member = self.members[id] else { return }
                if let error { self.onChange(.failure(error)); return }
                do {
                    guard Auth.auth().currentUser?.uid == self.viewerID else { throw ReadingDiscussionError.loginRequired }
                    let user = snapshot?.exists == true ? try snapshot?.data(as: AppUser.self) : nil
                    self.members[id] = ReadingDiscussionMember(participant: member.participant, user: user)
                    self.onChange(.success(self.members))
                } catch { self.onChange(.failure(error)) }
            }
        }
    }

    func stop() {
        active = false
        listener?.remove(); listener = nil
        for listener in userListeners.values { listener.remove() }
        userListeners = [:]
    }
}
