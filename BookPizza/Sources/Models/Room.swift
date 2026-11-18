//
//  Room.swift
//  BookPizza
//
//  Created by kosoobin on 10/2/26.
//

import Foundation

/// 방 생성 시 선택하는 교환독서 기능 모드
nonisolated enum RoomMode: String, Codable, CaseIterable, Hashable, Sendable {
    case basic
    case voice
    case image

    var title: String {
        switch self {
        case .basic: String(localized: "기본모드")
        case .voice: String(localized: "음성모드")
        case .image: String(localized: "이미지모드")
        }
    }

    var iconAssetName: String? {
        switch self {
        case .basic: nil
        case .voice: "mic"
        case .image: "image"
        }
    }

    var guideDescription: String {
        switch self {
        case .basic: String(localized: "글, 필기, 음성, 이미지로 기록할 수 있어요.")
        case .voice: String(localized: "음성메모로만 기록할 수 있어요.")
        case .image: String(localized: "이미지, 사진으로만 기록할 수 있어요.")
        }
    }
}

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
    /// 방 생성 시 선택한 교환독서 기능 모드
    let mode: RoomMode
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
        mode: RoomMode = .basic,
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
        self.mode = mode
        self.endDate = endDate
        self.isVisible = isVisible
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case bookId
        case hostId
        case code
        case status
        case startDate
        case mode
        case endDate
        case isVisible
    }

    /// mode 필드가 없던 기존 Firestore 방은 기본 모드로 호환한다.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        bookId = try container.decode(String.self, forKey: .bookId)
        hostId = try container.decode(String.self, forKey: .hostId)
        code = try container.decode(String.self, forKey: .code)
        status = try container.decode(RoomStatus.self, forKey: .status)
        startDate = try container.decode(Date.self, forKey: .startDate)
        mode = try container.decodeIfPresent(RoomMode.self, forKey: .mode) ?? .basic
        endDate = try container.decodeIfPresent(Date.self, forKey: .endDate)
        isVisible = try container.decodeIfPresent(Bool.self, forKey: .isVisible)
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(bookId, forKey: .bookId)
        try container.encode(hostId, forKey: .hostId)
        try container.encode(code, forKey: .code)
        try container.encode(status, forKey: .status)
        try container.encode(startDate, forKey: .startDate)
        try container.encode(mode, forKey: .mode)
        try container.encodeIfPresent(endDate, forKey: .endDate)
        try container.encodeIfPresent(isVisible, forKey: .isVisible)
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
