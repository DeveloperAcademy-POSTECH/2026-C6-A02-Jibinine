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
    /// 마지막으로 읽은 페이지. 완독 후에도 다시 읽던 위치로 갱신한다.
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

    /// 완독 후에는 다시 읽는 위치나 전체 쪽수가 달라져도 진도율 100%를 유지한다.
    func progress(pageCount: Int) -> Double {
        if isFinished { return 1.0 }
        guard pageCount > 0 else { return 0 }
        return min(Double(currentPage) / Double(pageCount), 1.0)
    }

    /// 완독 여부
    var isFinished: Bool {
        finishedAt != nil
    }
}
