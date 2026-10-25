import Foundation

/// 푸시 배너와 별개로 서버가 계정별 알림함에 저장하는 대화 생성 기록.
nonisolated struct HomeNotification: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let kind: String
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
