//
//  Room.swift
//  BookPizza
//
//  Created by kosoobin on 10/2/26.
//

import Foundation

/// 교환독서 방
nonisolated struct Room: Identifiable, Codable, Hashable {
    /// 최대 인원 (고정)
    static let maxMembers = 6

    let id: String
    var name: String
    /// 함께 읽는 책 → Book
    let bookId: String
    /// 방을 만든 사람 → AppUser (방 생성 외 권한 차이는 없음)
    let hostId: String
    /// 초대 코드 (대문자+숫자 6자리, 규칙: InviteCode)
    let code: String
    var status: RoomStatus
    /// 방 생성일 = 교환독서 시작일
    let startDate: Date
    /// 전원 완독한 날짜 (완독 전에는 nil)
    var endDate: Date?
    /// 목록 노출 여부. 기존 문서에는 필드가 없으므로 nil도 노출로 처리한다.
    let isVisible: Bool?

    init(
        id: String,
        name: String,
        bookId: String,
        hostId: String,
        code: String,
        status: RoomStatus,
        startDate: Date,
        endDate: Date?,
        isVisible: Bool? = nil
    ) {
        self.id = id
        self.name = name
        self.bookId = bookId
        self.hostId = hostId
        self.code = code
        self.status = status
        self.startDate = startDate
        self.endDate = endDate
        self.isVisible = isVisible
    }

    // 참여자는 저장하지 않음 → Participant에서 roomId로 조회
    // 진도율은 저장하지 않음 → Participant.currentPage로 계산
}

nonisolated extension Room {
    /// 필드가 없던 기존 방은 이전 동작처럼 목록에 노출한다.
    var isVisibleInList: Bool {
        isVisible ?? true
    }

    /// 초대 코드 생성 (규칙은 InviteCode에서 관리)
    static func makeCode() -> String {
        InviteCode.make()
    }
}
