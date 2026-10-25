import Foundation

/// 푸시 배너와 별개로 서버가 계정별 알림함에 저장하는 대화·댓글 알림.
nonisolated struct HomeNotification: Identifiable, Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case discussionCreated
        case commentOnOwnDiscussion
        case commentOnParticipatedDiscussion
    }

    let id: String
    let kind: Kind
    let recipientId: String
    let authorId: String
    let authorName: String
    let roomId: String
    let roomName: String
    let bookId: String
    let bookTitle: String
    let discussionId: String
    let page: Int
    let preview: String
    let createdAt: Date
    let isRead: Bool
}
