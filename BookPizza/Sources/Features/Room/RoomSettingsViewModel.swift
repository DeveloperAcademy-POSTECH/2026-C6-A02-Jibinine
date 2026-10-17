//
//  RoomSettingsViewModel.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/17/26.
//

import Observation

/// 방 설정의 표시 정보와 수정 중인 방 이름을 보관한다.
@MainActor
@Observable
final class RoomSettingsViewModel {
    let roomId: String
    let inviteCode: String?
    let myCharacter: RoomCardCharacter?
    var roomName: String

    init(
        roomId: String,
        roomName: String,
        inviteCode: String?,
        myCharacter: RoomCardCharacter?
    ) {
        self.roomId = roomId
        self.roomName = roomName
        self.inviteCode = inviteCode
        self.myCharacter = myCharacter
    }
}
