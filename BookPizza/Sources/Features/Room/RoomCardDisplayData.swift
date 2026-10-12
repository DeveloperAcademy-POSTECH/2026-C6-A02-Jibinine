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
    let name: String
    let bookTitle: String
    let bookSubtitle: String
    let coverImageURL: URL?
    let members: [Member]
    let status: RoomStatus
    /// 0...1 범위의 표시 값. 전체 진도 계산은 데이터를 제공하는 쪽에서 담당한다.
    // TODO: 팀에서 전체 진도 계산 기준을 합의하면 ViewModel에서 계산한 값을 전달한다.
    let overallProgress: Double?
    let myProgress: Double?
    /// 읽기 위치 정책에 따라 호출하는 쪽에서 버튼 문구를 전달한다.
    // TODO: 이어 읽기 정책을 합의하면 호출하는 화면에서 버튼 문구와 읽기 위치를 결정한다.
    let readButtonTitle: String

    nonisolated struct Member: Identifiable {
        let id: String
        let nickname: String
        /// 프로필 공통 값이 아니라 이 방에서 선택한 캐릭터.
        // TODO: Service 연결 시 참여자의 방별 캐릭터 선택값을 변환해 전달한다.
        let character: RoomCardCharacter?

        init(id: String, nickname: String, character: RoomCardCharacter? = nil) {
            self.id = id
            self.nickname = nickname
            self.character = character
        }
    }
}
