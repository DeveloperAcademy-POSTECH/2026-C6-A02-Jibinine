//
//  Participant.swift
//  BookPizza
//
//  Created by kosoobin on 10/2/26.
//

import Foundation

/// 방 × 사용자 (방마다 달라지는 참여 정보)
nonisolated struct Participant: Identifiable, Codable, Hashable {
    /// "\(roomId)_\(userId)" — 같은 사람이 같은 방에 중복 입장하는 것을 막음
    let id: String
    /// → Room
    let roomId: String
    /// → AppUser
    let userId: String
    /// 방 안에서 내 색 (같은 방 안에서 중복 불가)
    var color: ParticipantColor
    /// 어디까지 읽었는지 (책갈피 저장 시 갱신)
    var currentPage: Int
    let joinedAt: Date
    /// 완독 처리 시각 (완독 직후 화면에서 "완료" 또는 "다음에 할게요"를 누른 시점, 미완독이면 nil)
    var finishedAt: Date?
}

nonisolated extension Participant {
    /// 새로 입장할 때 사용. id는 roomId, userId로 자동 생성
    init(roomId: String, userId: String, color: ParticipantColor, joinedAt: Date = .now) {
        self.init(
            id: Participant.makeId(roomId: roomId, userId: userId),
            roomId: roomId,
            userId: userId,
            color: color,
            currentPage: 0,
            joinedAt: joinedAt
        )
    }

    static func makeId(roomId: String, userId: String) -> String {
        "\(roomId)_\(userId)"
    }

    /// 진도율 (0.0 ~ 1.0)
    func progress(pageCount: Int) -> Double {
        guard pageCount > 0 else { return 0 }
        return min(Double(currentPage) / Double(pageCount), 1.0)
    }

    /// 완독 여부
    var isFinished: Bool {
        finishedAt != nil
    }
}
