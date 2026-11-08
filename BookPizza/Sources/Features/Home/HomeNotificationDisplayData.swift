//
//  HomeNotificationDisplayData.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

/// 기존 알림 행의 배치를 바꾸지 않고 종류별 문구와 내용을 전달한다.
nonisolated struct HomeNotificationDisplayData: Identifiable {
    let id: String
    let roomId: String
    var roomName: String
    let bookTitle: String
    let page: Int?
    let authorName: String
    let comment: String
    var isRead = false
    var discussionId: String? = nil
    var bookId: String? = nil
    var kind: HomeNotification.Kind = .commentOnOwnDiscussion

    var iconName: String {
        switch kind {
        case .roomJoined: "new-member"
        case .discussionCreated: "comment-plus"
        case .commentOnOwnDiscussion, .commentOnParticipatedDiscussion: "comments"
        }
    }

    var message: String {
        switch kind {
        case .roomJoined: "님이 방에 들어왔어요"
        case .discussionCreated: "님이 대화의 장을 열었어요"
        case .commentOnOwnDiscussion: "님이 내 대화의 장에 댓글을 달았어요."
        case .commentOnParticipatedDiscussion: "님이 내가 댓글을 남긴 대화의 장에 댓글을 달았어요."
        }
    }

    var bodyText: String {
        kind == .roomJoined ? roomName : comment
    }

    var contextText: String? {
        guard kind != .roomJoined else { return nil }
        let context = "\(roomName) · \(bookTitle)"
        guard let page else { return context }
        return "\(context) · \(page)쪽"
    }

    var accessibilityLabel: String {
        var details = [authorName + message, "방 이름: \(roomName)"]
        if kind != .roomJoined {
            if !comment.isEmpty {
                let contentTitle = kind == .discussionCreated ? "대화의 장 제목" : "댓글 내용"
                details.append("\(contentTitle): \(comment)")
            }
            details.append("책 제목: \(bookTitle)")
            if let page { details.append("페이지: \(page)쪽") }
        }
        return details.joined(separator: "\n")
    }
}

nonisolated extension HomeNotificationDisplayData {
    init(notification: HomeNotification) {
        self.init(id: notification.id, roomId: notification.roomId, roomName: notification.roomName,
                  bookTitle: notification.bookTitle, page: notification.page, authorName: notification.authorName,
                  comment: notification.preview, isRead: notification.isRead,
                  discussionId: notification.discussionId, bookId: notification.bookId, kind: notification.kind)
    }
}
