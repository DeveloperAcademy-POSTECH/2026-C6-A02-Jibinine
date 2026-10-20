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
    private(set) var selectedRoomId: String?
    private(set) var notifications: [HomeNotificationDisplayData]
    private var bookIdsByRoom: [String: String] = [:]

    var completedRooms: [RoomCardDisplayData] {
        rooms.filter { $0.status == .finished }
    }

    var selectedRoom: RoomCardDisplayData? {
        rooms.first { $0.id == selectedRoomId }
    }

    /// 최근에 책을 읽은 순서로 전달한다. 생성일·진도율로 최근 독서 순서를 추측하지 않는다.
    /// 완독한 방도 상단 카드와 방 선택 메뉴에서 다시 읽을 수 있으므로 함께 유지한다.
    // TODO: 데이터 연동 시 로그인 사용자의 마지막 독서 시각을 저장·조회하는 방식에 맞춰 정렬한 목록을 전달한다.
    init(
        roomsByRecentReading: [RoomCardDisplayData] = [],
        notifications: [HomeNotificationDisplayData] = []
    ) {
        rooms = roomsByRecentReading.filter { $0.status == .reading || $0.status == .finished }
        self.notifications = notifications
        selectedRoomId = rooms.first?.id
    }

    func selectRoom(id: String) {
        guard rooms.contains(where: { $0.id == id }) else { return }
        selectedRoomId = id
    }

    /// 새 조회 결과에도 직접 고른 방을 유지한다. 방이 사라지면 완독 여부와 관계없이 최근 독서 방으로 돌아간다.
    func updateRooms(roomsByRecentReading: [RoomCardDisplayData]) {
        rooms = roomsByRecentReading.filter { $0.status == .reading || $0.status == .finished }
        bookIdsByRoom = bookIdsByRoom.filter { roomId, _ in rooms.contains { $0.id == roomId } }
        if !rooms.contains(where: { $0.id == selectedRoomId }) {
            selectedRoomId = rooms.first?.id
        }
    }

    /// 내 방 전체를 다시 불러와 교체한다. 직접 고른 방과 알림 표시는 유지한다.
    // TODO: 최근 독서 순서 저장 방식이 정해지면 정렬을 바꾼다. (지금은 시작일 최신순)
    func reloadRooms(using loader: HomeRoomLoader) async throws {
        let details = try await loader.loadRooms()
        try Task.checkCancellation()
        updateRooms(roomsByRecentReading: details.map { makeCard(from: $0) })
        for detail in details {
            bookIdsByRoom[detail.id] = detail.bookId
        }
    }

    /// 상세를 열기만 했을 때는 최근 독서 순서를 바꾸지 않고 표시 정보만 갱신한다.
    func applyDetail(_ detail: RoomDetailDisplayData) {
        bookIdsByRoom[detail.id] = detail.bookId
        let card = makeCard(from: detail)
        if let index = rooms.firstIndex(where: { $0.id == detail.id }) {
            rooms[index] = card
        } else {
            rooms.append(card)
        }
        if selectedRoomId == nil { selectedRoomId = card.id }
    }

    /// 방 상세 표시 정보 → 홈 카드 (알림 표시 여부는 기존 카드 값 유지)
    private func makeCard(from detail: RoomDetailDisplayData) -> RoomCardDisplayData {
        let detailViewModel = RoomDetailViewModel(detail: detail)
        return RoomCardDisplayData(
            id: detail.id,
            name: detail.name,
            bookTitle: detail.bookTitle,
            bookSubtitle: detail.bookSubtitle,
            coverImageURL: detail.coverImageURL,
            members: detail.members.map {
                .init(id: $0.userId, nickname: $0.nickname, character: $0.character)
            },
            status: detail.status,
            overallProgress: detailViewModel.overallProgress,
            myProgress: detailViewModel.myProgress,
            readButtonTitle: detailViewModel.isMyReadingFinished ? "책 읽기" : "책 이어 읽기",
            myMemberId: detailViewModel.myMember?.userId,
            hasUnreadNotifications: rooms.first(where: { $0.id == detail.id })?.hasUnreadNotifications ?? false
        )
    }

    func updateRoomName(roomId: String, name: String) {
        guard let index = rooms.firstIndex(where: { $0.id == roomId }) else { return }
        rooms[index].name = name
        for index in notifications.indices where notifications[index].roomId == roomId {
            notifications[index].roomName = name
        }
    }

    func updateCharacter(roomId: String, userId: String, character: RoomCardCharacter) {
        guard let roomIndex = rooms.firstIndex(where: { $0.id == roomId }),
              let memberIndex = rooms[roomIndex].members.firstIndex(where: { $0.id == userId }) else { return }
        rooms[roomIndex].members[memberIndex].character = character
    }

    func removeRoom(id: String) {
        rooms.removeAll { $0.id == id }
        notifications.removeAll { $0.roomId == id }
        bookIdsByRoom.removeValue(forKey: id)
        if selectedRoomId == id { selectedRoomId = rooms.first?.id }
    }

    func bookId(forRoom id: String) -> String? {
        bookIdsByRoom[id]
    }

    /// 알림은 선택한 방과 무관한 전체 목록을 전달한다. 읽음 상태와 실제 조회는 추후 연결한다.
    func updateNotifications(_ notifications: [HomeNotificationDisplayData]) {
        self.notifications = notifications
    }

    func importNewRooms(using loader: HomeRoomLoader) async throws {
        let details = try await loader.loadNewRooms(excluding: Set(rooms.map(\.id)))
        try Task.checkCancellation()
        for detail in details { applyDetail(detail) }
    }
}
