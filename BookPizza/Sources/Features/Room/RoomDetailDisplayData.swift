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
}
