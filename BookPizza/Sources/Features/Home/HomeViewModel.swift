//
//  HomeViewModel.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

import Foundation
import Observation

/// 홈에서 선택할 방·완독한 방과 사용자가 선택한 방을 관리한다.
@MainActor
@Observable
final class HomeViewModel {
    private(set) var rooms: [RoomCardDisplayData]
    private(set) var completedRooms: [RoomCardDisplayData]
    private(set) var selectedRoomId: String?

    var selectedRoom: RoomCardDisplayData? {
        rooms.first { $0.id == selectedRoomId }
    }

    /// 최근에 책을 읽은 순서로 전달한다. 생성일·진도율로 최근 독서 순서를 추측하지 않는다.
    /// 완독한 방도 상단 카드와 방 선택 메뉴에서 다시 읽을 수 있으므로 함께 유지한다.
    // TODO: 데이터 연동 시 로그인 사용자의 마지막 독서 시각을 저장·조회하는 방식에 맞춰 정렬한 목록을 전달한다.
    init(roomsByRecentReading: [RoomCardDisplayData] = []) {
        rooms = roomsByRecentReading.filter { $0.status == .reading || $0.status == .finished }
        completedRooms = roomsByRecentReading.filter { $0.status == .finished }
        selectedRoomId = rooms.first?.id
    }

    func selectRoom(id: String) {
        guard rooms.contains(where: { $0.id == id }) else { return }
        selectedRoomId = id
    }

    /// 새 조회 결과에도 직접 고른 방을 유지한다. 방이 사라지면 완독 여부와 관계없이 최근 독서 방으로 돌아간다.
    func updateRooms(roomsByRecentReading: [RoomCardDisplayData]) {
        rooms = roomsByRecentReading.filter { $0.status == .reading || $0.status == .finished }
        completedRooms = roomsByRecentReading.filter { $0.status == .finished }
        if !rooms.contains(where: { $0.id == selectedRoomId }) {
            selectedRoomId = rooms.first?.id
        }
    }
}
