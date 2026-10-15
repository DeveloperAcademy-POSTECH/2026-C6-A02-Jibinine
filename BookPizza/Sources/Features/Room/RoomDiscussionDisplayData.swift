//
//  RoomDiscussionDisplayData.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/15/26.
//

import Foundation

/// 대화 카드에 필요한 표시 정보. 공용 저장 모델·Service와 분리한다.
nonisolated struct RoomDiscussionDisplayData: Identifiable {
    let id: String
    let roomId: String
    let authorName: String
    /// 작성자가 해당 방에서 선택한 캐릭터.
    let authorCharacter: RoomCardCharacter?
    let title: String
    let page: Int
    /// 투표가 없는 대화는 nil, 투표가 있고 참여자가 없으면 0.
    let voteCount: Int?
    let commentCount: Int
    let createdAt: Date
    /// 댓글이 없으면 nil. Service 연결 시 최신 댓글 작성 시각을 함께 전달한다.
    let lastCommentAt: Date?
}
