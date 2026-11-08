//
//  RoomCardDisplayData.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/12/26.
//

import Foundation

/// 방 카드에 필요한 표시 정보. Firestore에 저장하는 모델과 분리한다.
nonisolated struct RoomCardDisplayData: Identifiable {
    let id: String
    var name: String
    let bookId: Book.ID
    let bookTitle: String
    let bookAuthor: String
    let bookSubtitle: String
    let coverImageURL: URL?
    var members: [Member]
    let status: RoomStatus
    let mode: RoomMode
    /// 이 방에서 현재 사용자가 읽지 않은 알림이 있는지 여부. 방의 진행 상태와 무관하다.
    /// - 교환독서 탭에서는 앱 알림함(NotificationInbox)의 최신 값으로 화면에 그릴 때 바꿔 넣는다 (RoomListView)
    var hasUnreadNotifications: Bool
    /// 참여자들의 개인 진도율 평균. 완독자는 다시 읽던 위치와 관계없이 1로 계산한다.
    // TODO: Service 연결 시 참여자 진도율의 평균을 계산해 전달한다.
    let overallProgress: Double?
    /// 내 진도율. 완독 전에는 마지막 읽은 페이지 / 총 페이지, 완독 후에는 1을 유지한다.
    let myProgress: Double?
    /// 호출하는 쪽에서 마지막 읽은 페이지에 따라 버튼 문구를 전달한다.
    // TODO: 읽는 중 화면 연결 시 진도 계산에 쓰는 마지막 읽은 페이지로 이어 읽는다.
    let readButtonTitle: String
    /// members의 id 중 나에 해당하는 값. 다른 방의 캐릭터를 사용하지 않는다.
    // TODO: Service 연결 시 로그인 사용자에 해당하는 참여자의 표시 id를 전달한다.
    let myMemberId: String?

    var myCharacter: RoomCardCharacter? {
        guard let myMemberId else { return nil }
        return members.first { $0.id == myMemberId }?.character
    }

    /// 홈의 진행 중 카드와 완독 피자에서 같은 순서로 읽는 방·책 정보.
    var accessibilityDetails: String {
        let participants = members.map(\.nickname).joined(separator: ", ")
        let participantLabel = members.isEmpty
            ? "참여자: 총 0명"
            : "참여자: \(participants). 총 \(members.count)명"
        return [
            participantLabel,
            "알람: \(hasUnreadNotifications ? "있음" : "없음")",
            "교환독서 상태: \(status == .finished ? "완독" : "진행 중")",
            "책 제목: \(bookTitle)",
            "작가 및 출판 정보: \(bookSubtitle)"
        ].joined(separator: ". ")
    }

    init(
        id: String,
        name: String,
        bookId: Book.ID,
        bookTitle: String,
        bookAuthor: String,
        bookSubtitle: String,
        coverImageURL: URL?,
        members: [Member],
        status: RoomStatus,
        mode: RoomMode = .basic,
        overallProgress: Double?,
        myProgress: Double?,
        readButtonTitle: String,
        myMemberId: String? = nil,
        hasUnreadNotifications: Bool = false
    ) {
        self.id = id
        self.name = name
        self.bookId = bookId
        self.bookTitle = bookTitle
        self.bookAuthor = bookAuthor
        self.bookSubtitle = bookSubtitle
        self.coverImageURL = coverImageURL
        self.members = members
        self.status = status
        self.mode = mode
        self.hasUnreadNotifications = hasUnreadNotifications
        self.overallProgress = overallProgress
        self.myProgress = myProgress
        self.readButtonTitle = readButtonTitle
        self.myMemberId = myMemberId
    }

    nonisolated struct Member: Identifiable {
        /// 사용자 ID. 상세 화면의 방별 Participant ID와 구분한다.
        let id: String
        let nickname: String
        /// 프로필 공통 값이 아니라 이 방에서 선택한 캐릭터.
        // TODO: Service 연결 시 참여자의 방별 캐릭터 선택값을 변환해 전달한다.
        var character: RoomCardCharacter?

        init(id: String, nickname: String, character: RoomCardCharacter? = nil) {
            self.id = id
            self.nickname = nickname
            self.character = character
        }
    }
}
