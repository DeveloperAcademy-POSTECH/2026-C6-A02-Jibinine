//
//  HomeNotificationDisplayData.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

/// 홈의 댓글 알림 표시 정보. 공용 알림 저장 모델과 분리한다.
nonisolated struct HomeNotificationDisplayData: Identifiable {
    let id: String
    let roomId: String
    var roomName: String
    let bookTitle: String
    let page: Int
    let authorName: String
    let comment: String
    var isRead = false
}
