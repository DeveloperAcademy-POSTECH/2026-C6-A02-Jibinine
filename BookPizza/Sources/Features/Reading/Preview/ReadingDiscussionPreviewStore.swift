import Combine
import Foundation

/// Canvas에서 직접 입력한 내용만 메모리에 보관한다. 앱 실행에는 주입하지 않는다.
@MainActor
final class ReadingDiscussionPreviewStore: ReadingDiscussionService {
    private let participant: Participant
    private let values = CurrentValueSubject<[String: Discussion], Never>([:])
    private let comments = CurrentValueSubject<[String: DiscussionComment], Never>([:])
    private var reports: [String: DiscussionReport] = [:]

    init(participant: Participant) { self.participant = participant }

    func observe(scope: AnnotationScope, viewerID: String,
                 onChange: @escaping @MainActor (Result<[Discussion], Error>) -> Void) -> AnyCancellable {
        values.sink { values in
            onChange(.success(values.values.filter {
                $0.roomId == scope.roomId && $0.bookId == scope.bookId && $0.editionID == scope.editionID
                    && scope.pageKeys.contains($0.pageKey) && !$0.isDeleting
            }))
        }
    }

    func observeMembers(roomID: String, viewerID: String,
                        onChange: @escaping @MainActor (Result<[String: ReadingDiscussionMember], Error>) -> Void) -> AnyCancellable {
        onChange(.success([participant.userId: .init(participant: participant, user: nil)]))
        return AnyCancellable {}
    }

    func observeComments(discussionID: String, roomID: String, viewerID: String,
                         onChange: @escaping @MainActor (Result<[DiscussionComment], Error>) -> Void) -> AnyCancellable {
        comments.sink { values in
            onChange(.success(values.values.filter {
                $0.discussionId == discussionID && $0.roomId == roomID
            }.sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }))
        }
    }

    func create(_ discussion: Discussion, actorID: String) async throws {
        try requireMember(actorID)
        guard discussion.isValid, discussion.authorId == actorID, values.value[discussion.id] == nil else {
            throw ReadingDiscussionError.invalidData
        }
        var updated = values.value
        updated[discussion.id] = discussion
        values.send(updated)
    }

    func update(_ discussion: Discussion, actorID: String) async throws {
        var original = try original(discussion.id, actorID: actorID)
        guard original.authorId == actorID else { throw ReadingDiscussionError.notOwner }
        guard !original.hasVotes || original.options == discussion.options else { throw ReadingDiscussionError.pollLocked }
        original.title = discussion.title; original.body = discussion.body; original.options = discussion.options
        guard original.isValid else { throw ReadingDiscussionError.invalidData }
        store(original)
    }

    func move(_ discussion: Discussion, x: Double, y: Double, actorID: String) async throws {
        var original = try original(discussion.id, actorID: actorID)
        guard original.authorId == actorID else { throw ReadingDiscussionError.notOwner }
        guard original.pageKey == discussion.pageKey, original.editionID == discussion.editionID,
              original.bookId == discussion.bookId, original.page == discussion.page,
              x.isFinite, y.isFinite, (0...1).contains(x), (0...1).contains(y) else {
            throw ReadingDiscussionError.invalidData
        }
        original.x = x; original.y = y; original.updatedAt = .now
        store(original)
    }

    func delete(_ discussion: Discussion, actorID: String) async throws {
        let original = try original(discussion.id, actorID: actorID)
        guard original.authorId == actorID else { throw ReadingDiscussionError.notOwner }
        var updated = values.value
        updated[discussion.id] = nil
        comments.send(comments.value.filter { $0.value.discussionId != discussion.id })
        values.send(updated)
    }

    func vote(in discussion: Discussion, optionID: String, actorID: String) async throws {
        var original = try original(discussion.id, actorID: actorID)
        guard original.options.contains(where: { $0.id == optionID }) else { throw ReadingDiscussionError.invalidData }
        original.votes[actorID] = optionID
        store(original)
    }

    func addComment(_ comment: DiscussionComment, actorID: String) async throws {
        var original = try original(comment.discussionId, actorID: actorID)
        guard comment.authorId == actorID, !comment.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ReadingDiscussionError.invalidData
        }
        var updated = comments.value
        updated[comment.id] = comment
        comments.send(updated)
        original.commentCount += 1
        original.lastCommentAt = comment.createdAt
        store(original)
    }

    func deleteComment(_ comment: DiscussionComment, actorID: String) async throws {
        var parent = try original(comment.discussionId, actorID: actorID)
        guard let current = comments.value[comment.id] else { return }
        guard current.roomId == comment.roomId, current.discussionId == comment.discussionId else {
            throw ReadingDiscussionError.unavailable
        }
        guard current.authorId == actorID else { throw ReadingDiscussionError.notOwner }
        guard parent.commentCount > 0 else { throw ReadingDiscussionError.invalidData }
        var updated = comments.value
        updated[comment.id] = nil
        comments.send(updated)
        parent.commentCount -= 1
        store(parent)
    }

    func submitReport(_ report: DiscussionReport, actorID: String) async throws {
        let parent = try original(report.discussionId, actorID: actorID)
        guard report.isValid, report.reporterId == actorID, report.roomId == parent.roomId,
              report.bookId == parent.bookId else { throw ReadingDiscussionError.invalidReport }
        switch report.targetKind {
        case .discussion:
            guard report.targetId == parent.id, report.targetAuthorId == parent.authorId else {
                throw ReadingDiscussionError.invalidReport
            }
        case .comment:
            guard let comment = comments.value[report.targetId], comment.discussionId == parent.id,
                  comment.roomId == parent.roomId, comment.authorId == report.targetAuthorId else {
                throw ReadingDiscussionError.invalidReport
            }
        }
        reports[report.id] = report
    }

    private func original(_ id: String, actorID: String) throws -> Discussion {
        try requireMember(actorID)
        guard let value = values.value[id], !value.isDeleting else { throw ReadingDiscussionError.unavailable }
        return value
    }

    private func requireMember(_ id: String) throws {
        guard id == participant.userId else { throw ReadingDiscussionError.notParticipant }
    }

    private func store(_ discussion: Discussion) {
        var updated = values.value
        updated[discussion.id] = discussion
        values.send(updated)
    }
}
