//
//  RoomStatus.swift
//  BookPizza
//
//  Created by kosoobin on 10/2/26.
//

import Foundation

nonisolated enum RoomStatus: String, Codable {
    case waiting   // 참여자 2명 미만 (방장 혼자)
    case reading   // 진행 중
    case finished  // 전원 완독

    // TODO: 방 카드 상태 뱃지에 쓸 텍스트를 반환하는 computed property
    // var badgeTitle: String { switch self { ... } }
}
