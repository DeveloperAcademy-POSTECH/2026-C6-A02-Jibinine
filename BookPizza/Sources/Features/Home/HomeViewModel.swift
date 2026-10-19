//
//  HomeViewModel.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

import Foundation
import Observation

/// 홈에 표시할 진행 중인 방과 사용자가 선택한 방을 관리한다.
@MainActor
@Observable
final class HomeViewModel {
    private(set) var readingRooms: [RoomCardDisplayData]
    private(set) var selectedRoomId: String?

    var selectedRoom: RoomCardDisplayData? {
        readingRooms.first { $0.id == selectedRoomId }
    }

    /// 최근에 책을 읽은 순서로 전달한다. 생성일·진도율로 최근 독서 순서를 추측하지 않는다.
    // TODO: 데이터 연동 시 로그인 사용자의 마지막 독서 시각을 저장·조회하는 방식에 맞춰 정렬한 목록을 전달한다.
    init(roomsByRecentReading: [RoomCardDisplayData] = []) {
        readingRooms = roomsByRecentReading.filter { $0.status == .reading }
        selectedRoomId = readingRooms.first?.id
    }

    func selectRoom(id: String) {
        guard readingRooms.contains(where: { $0.id == id }) else { return }
        selectedRoomId = id
    }

    /// 새 조회 결과에도 직접 고른 방을 유지한다. 그 방이 완독되거나 사라지면 최근 독서 방으로 돌아간다.
    func updateRooms(roomsByRecentReading: [RoomCardDisplayData]) {
        readingRooms = roomsByRecentReading.filter { $0.status == .reading }
        if !readingRooms.contains(where: { $0.id == selectedRoomId }) {
            selectedRoomId = readingRooms.first?.id
        }
    }
}
