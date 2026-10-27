import Foundation

/// 운영자가 Firestore 콘솔에서 확인하는 신고. 원문을 자동으로 숨기거나 삭제하지 않는다.
nonisolated struct DiscussionReport: Identifiable, Codable, Equatable {
    enum TargetKind: String, Codable {
        case discussion
        case comment
    }

    struct Target: Identifiable, Equatable {
        let kind: TargetKind
        let id: String
        let authorId: String
        let discussionId: String
        let roomId: String
        let bookId: String

        init(discussion: Discussion) {
            kind = .discussion
            id = discussion.id
            authorId = discussion.authorId
            discussionId = discussion.id
            roomId = discussion.roomId
            bookId = discussion.bookId
        }

        init(comment: DiscussionComment, discussion: Discussion) {
            kind = .comment
            id = comment.id
            authorId = comment.authorId
            discussionId = comment.discussionId
            roomId = comment.roomId
            bookId = discussion.bookId
        }
    }

    let id: String
    let reporterId: String
    let targetKind: TargetKind
    let targetId: String
    let targetAuthorId: String
    let discussionId: String
    let roomId: String
    let bookId: String
    let reason: String
    let createdAt: Date

    init(reporterId: String, target: Target, reason: String) {
        id = UUID().uuidString
        self.reporterId = reporterId
        targetKind = target.kind
        targetId = target.id
        targetAuthorId = target.authorId
        discussionId = target.discussionId
        roomId = target.roomId
        bookId = target.bookId
        self.reason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        createdAt = .now
    }

    var isValid: Bool {
        !id.isEmpty && !reporterId.isEmpty && !targetId.isEmpty && !targetAuthorId.isEmpty
            && !discussionId.isEmpty && !roomId.isEmpty && !bookId.isEmpty
            && reporterId != targetAuthorId && !reason.isEmpty && reason.count <= 1000
            && (targetKind != .discussion || targetId == discussionId)
    }
}
