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
    let name: String
    /// 참여자 입장일이 아닌 방 생성일 = 교환독서 시작일.
    let startDate: Date
    let bookId: String
    let bookTitle: String
    let bookSubtitle: String
    let coverImageURL: URL?
    let pageCount: Int
    // TODO: Service 연결 시 방별 캐릭터와 로그인 사용자의 참여자 ID를 함께 주입한다.
    let members: [Member]
    /// members의 id 중 현재 사용자에 해당하는 참여자 ID.
    let myMemberId: String?

    nonisolated struct Member: Identifiable {
        let id: String
        let nickname: String
        /// 이 방에서 선택한 캐릭터. 저장 모델의 색상과 임의로 대응시키지 않는다.
        let character: RoomCardCharacter?
        /// 이 참여자가 마지막으로 읽은 페이지.
        let currentPage: Int
    }
}
