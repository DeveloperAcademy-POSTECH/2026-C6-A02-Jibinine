//
//  RoomDetailDisplayData.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/15/26.
//

import Foundation

/// 방 상세에 필요한 표시 정보. Firestore에 저장하는 모델과 분리한다.
nonisolated struct RoomDetailDisplayData: Identifiable {
    let id: String
    var name: String
    /// Room.code. 아직 조회하지 못한 코드는 임의로 생성하지 않고 nil로 전달한다.
    let inviteCode: String?
    /// 참여자 입장일이 아닌 방 생성일 = 교환독서 시작일.
    let startDate: Date
    let status: RoomStatus
    let mode: RoomMode
    let endDate: Date?
    let bookId: String
    let bookTitle: String
    let bookAuthor: String
    let bookSubtitle: String
    let coverImageURL: URL?
    let pageCount: Int
    var members: [Member]
    /// members의 id 중 현재 사용자에 해당하는 참여자 ID.
    let myMemberId: String?
    /// 리뷰 작성 여부는 방 ID가 아닌 현재 사용자 ID + 책 ID로 판단한다.
    var reviews: [Review]
    /// RoomDetailLoader가 discussions 컬렉션에서 불러와 변환
    let discussions: [RoomDiscussionDisplayData]
    /// VoiceOver용 서지정보 문장 (Book.bibliographicAccessibilityText). 없으면(프리뷰 등) bookSubtitle을 읽는다
    var bookAccessibilitySubtitle: String? = nil

    nonisolated struct Member: Identifiable {
        let id: String
        let userId: String
        let nickname: String
        /// 이 방에서 선택한 캐릭터. 저장 색상은 공용 RoomCardCharacter 변환 규칙을 사용한다.
        var character: RoomCardCharacter?
        /// 이 참여자가 마지막으로 읽은 페이지. (방 상세의 참여자 구독으로 바뀔 수 있음)
        var currentPage: Int
        /// Participant.finishedAt과 동일하게 명시적인 완독 처리 시각을 사용한다. (방 상세의 참여자 구독으로 바뀔 수 있음)
        var finishedAt: Date?
    }
}
