//
//  Room.swift
//  BookPizza
//
//  Created by kosoobin on 10/2/26.
//

import Foundation

/// 교환독서 방
nonisolated struct Room: Identifiable, Codable, Hashable {
    /// 최소 인원 (이 인원이 되기 전까지 status는 waiting)
    static let minMembers = 2
    /// 최대 인원 (고정)
    static let maxMembers = 6

    let id: String
    var name: String
    /// 함께 읽는 책 → Book
    let bookId: String
    /// 방을 만든 사람 → AppUser (방 생성 외 권한 차이는 없음)
    let hostId: String
    /// 초대 코드 (형식 미정)
    let code: String
    var status: RoomStatus
    /// 방 생성일 = 교환독서 시작일
    let startDate: Date
    /// 전원 완독한 날짜 (완독 전에는 nil)
    var endDate: Date?

    // 참여자는 저장하지 않음 → Participant에서 roomId로 조회
    // 진도율은 저장하지 않음 → Participant.currentPage로 계산
}

nonisolated extension Room {
    /// 초대 코드 생성 (임시: 헷갈리는 문자 0/O, 1/I 제외한 대문자+숫자 6자리. 형식 확정 시 교체)
    static func makeCode(length: Int = 6) -> String {
        let characters = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        return String((0..<length).map { _ in characters.randomElement()! })
    }
}
