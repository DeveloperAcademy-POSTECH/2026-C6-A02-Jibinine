//
//  HomeNotificationDisplayData.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

/// 기존 댓글 프리뷰와 실제 대화 생성 알림이 사용하는 홈 표시 정보.
nonisolated struct HomeNotificationDisplayData: Identifiable {
    let id: String
    let roomId: String
    var roomName: String
    let bookTitle: String
    let page: Int
    let authorName: String
    let comment: String
    var isRead = false
    var discussionId: String? = nil
    var bookId: String? = nil

    var message: String {
        discussionId == nil ? "님이 내 대화의 장에 댓글을 달았어요." : "님이 대화의 장을 열었어요"
    }
}

nonisolated extension HomeNotificationDisplayData {
    init(notification: HomeNotification) {
        self.init(id: notification.id, roomId: notification.roomId, roomName: notification.roomName,
                  bookTitle: notification.bookTitle, page: notification.page, authorName: notification.authorName,
                  comment: notification.preview, isRead: notification.isRead,
                  discussionId: notification.discussionId, bookId: notification.bookId)
    }
}
