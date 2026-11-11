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
    /// 대화 본문 (대화의 장 전체보기 카드에 한 줄로 표시)
    var body: String = ""
}

extension Array where Element == RoomDiscussionDisplayData {
    /// 대화 작성·댓글 작성 중 더 최근에 활동한 순서 (방 상세 미리보기와 같은 기준)
    func sortedByRecentActivity() -> [RoomDiscussionDisplayData] {
        sorted { lhs, rhs in
            let leftDate = Swift.max(lhs.createdAt, lhs.lastCommentAt ?? lhs.createdAt)
            let rightDate = Swift.max(rhs.createdAt, rhs.lastCommentAt ?? rhs.createdAt)
            return leftDate == rightDate ? lhs.id < rhs.id : leftDate > rightDate
        }
    }
}

// MARK: - VoiceOver

extension RoomDiscussionDisplayData {
    /// 대화 카드를 VoiceOver로 읽을 문장 (방 상세 미리보기·전체보기 카드가 같이 쓴다)
    /// - 예) "대화: 주인공은 왜 떠났을까. 지석, 42쪽. 투표 3명 참여, 댓글 5개"
    /// - includesBody: 전체보기 카드처럼 본문 한 줄을 보여주는 곳에서는 본문도 읽는다
    /// - 아이콘(화살표·투표·댓글)과 캐릭터 이미지 대신 의미만 문장으로 읽는다
    func accessibilitySummary(using voiceOver: VoiceOverLocalization, includesBody: Bool = false) -> String {
        var sentences = [voiceOver("room.discussion.title", "대화: \(title)")]
        if includesBody, !body.isEmpty {
            sentences.append(voiceOver("room.discussion.body", "내용: \(body)"))
        }
        sentences.append(voiceOver("room.discussion.authorPage", "\(authorName), \(page)쪽"))

        var counts: [String] = []
        if let voteCount { counts.append(voiceOver("room.discussion.votes", "투표 \(voteCount)명 참여")) }
        counts.append(voiceOver("room.discussion.comments", "댓글 \(commentCount)개"))
        sentences.append(counts.joined(separator: ", "))

        return sentences.joined(separator: ". ")
    }
}
