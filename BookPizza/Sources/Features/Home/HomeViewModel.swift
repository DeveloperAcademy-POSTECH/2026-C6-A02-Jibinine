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
    private(set) var loadState: ListLoadState
    private(set) var selectedRoomId: String?
    private(set) var notifications: [HomeNotificationDisplayData]
    private var bookIdsByRoom: [String: String] = [:]
    var notificationErrorMessage: String?
    private(set) var isOpeningNotification = false
    private(set) var isDeletingNotifications = false
    @ObservationIgnored private var notificationService: (any HomeNotificationService)?
    @ObservationIgnored private var notificationUserId: String?

    /// 전체 방은 피자·알림에 유지하고, 상단에서 선택할 방만 진행 중인 방으로 제한한다.
    var readingRooms: [RoomCardDisplayData] {
        rooms.filter { $0.status == .reading }
    }

    var completedRooms: [RoomCardDisplayData] {
        rooms.filter { $0.status == .finished }
    }

    var selectedRoom: RoomCardDisplayData? {
        readingRooms.first { $0.id == selectedRoomId }
    }

    /// 최근에 책을 읽은 순서로 전달한다. 생성일·진도율로 최근 독서 순서를 추측하지 않는다.
    /// 완독한 방은 피자 목록에 유지하고, 진행 중인 방에서만 기본 선택을 정한다.
    // TODO: 데이터 연동 시 로그인 사용자의 마지막 독서 시각을 저장·조회하는 방식에 맞춰 정렬한 목록을 전달한다.
    init(
        roomsByRecentReading: [RoomCardDisplayData]? = nil,
        notifications: [HomeNotificationDisplayData] = []
    ) {
        // nil은 미조회, 명시적인 빈 배열은 조회가 끝난 빈 목록으로 취급한다.
        rooms = (roomsByRecentReading ?? []).filter { $0.status == .reading || $0.status == .finished }
        loadState = ListLoadState(hasLoadedContent: roomsByRecentReading != nil)
        self.notifications = notifications
        selectedRoomId = rooms.first(where: { $0.status == .reading })?.id
    }

    func selectRoom(id: String) {
        guard readingRooms.contains(where: { $0.id == id }) else { return }
        selectedRoomId = id
    }

    /// 직접 고른 진행 중인 방을 유지한다. 완독되거나 사라지면 다른 진행 중인 방을 선택한다.
    func updateRooms(roomsByRecentReading: [RoomCardDisplayData]) {
        rooms = roomsByRecentReading.filter { $0.status == .reading || $0.status == .finished }
        bookIdsByRoom = bookIdsByRoom.filter { roomId, _ in rooms.contains { $0.id == roomId } }
        reconcileSelection()
        loadState.markContentAvailable()
    }

    /// 내 방 전체를 다시 불러와 교체한다. 직접 고른 방과 알림 표시는 유지한다.
    // TODO: 최근 독서 순서 저장 방식이 정해지면 정렬을 바꾼다. (지금은 시작일 최신순)
    func reloadRooms(using loader: RoomDetailLoader) async throws {
        let requestID = loadState.begin()
        do {
            let details = try await loader.loadRooms()
            try Task.checkCancellation()
            guard loadState.isCurrent(requestID) else { throw CancellationError() }
            updateRooms(roomsByRecentReading: details.map { makeCard(from: $0) })
            for detail in details {
                bookIdsByRoom[detail.id] = detail.bookId
            }
            loadState.finish(requestID)
        } catch {
            // 새 요청이 시작됐다면 이전 응답·실패로 현재 화면 상태를 바꾸지 않는다.
            guard loadState.isCurrent(requestID) else { throw CancellationError() }
            loadState.fail(requestID, isCancelled: error is CancellationError || Task.isCancelled)
            throw error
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
        reconcileSelection()
        loadState.markContentAvailable()
    }

    /// 방 상세 표시 정보 → 홈 카드 (알림 표시 여부는 기존 카드 값 유지)
    private func makeCard(from detail: RoomDetailDisplayData) -> RoomCardDisplayData {
        RoomCardDisplayData(
            detail: detail,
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
        reconcileSelection()
    }

    private func reconcileSelection() {
        let candidates = readingRooms
        guard !candidates.contains(where: { $0.id == selectedRoomId }) else { return }
        selectedRoomId = candidates.first?.id
    }

    func bookId(forRoom id: String) -> String? {
        bookIdsByRoom[id]
    }

    /// 알림은 선택한 방과 무관한 전체 목록을 전달한다.
    func updateNotifications(_ notifications: [HomeNotificationDisplayData]) {
        self.notifications = notifications
    }

    /// 현재 홈에 전달된 전체 방의 알림을 읽음 처리한다. 이후 추가된 알림에는 적용하지 않는다.
    func markAllNotificationsAsRead() {
        let ids = notifications.filter { !$0.isRead }.map(\.id)
        guard let service = notificationService, let userId = notificationUserId else {
            // Service를 연결하지 않는 프리뷰에서는 기존 로컬 읽음 동작을 유지한다.
            for index in notifications.indices { notifications[index].isRead = true }
            return
        }
        Task {
            do { try await service.markRead(userId: userId, ids: ids) }
            catch { notificationErrorMessage = "알림을 읽음 처리하지 못했어요. 잠시 후 다시 시도해 주세요." }
        }
    }

    /// 삭제 시작 시점의 목록만 제거한다. 새 알림과 다른 사용자의 알림은 건드리지 않는다.
    func deleteAllNotifications() async {
        guard !isDeletingNotifications, !notifications.isEmpty else { return }
        let ids = Set(notifications.map(\.id))
        guard let service = notificationService, let userId = notificationUserId else {
            // Service가 없는 프리뷰에서도 같은 삭제 동작을 확인할 수 있다.
            notifications.removeAll { ids.contains($0.id) }
            return
        }

        isDeletingNotifications = true
        defer { isDeletingNotifications = false }
        do {
            try Task.checkCancellation()
            try await service.deleteNotifications(userId: userId, ids: Array(ids))
            guard notificationUserId == userId else { return }
            notifications.removeAll { ids.contains($0.id) }
        } catch {
            guard notificationUserId == userId, !Task.isCancelled, !(error is CancellationError) else { return }
            // 서버 구독이 실제 삭제·실패 결과를 반영한다. 전체 목록을 복원하면 새 알림이 사라질 수 있다.
            notificationErrorMessage = "알림을 지우지 못했어요. 잠시 후 다시 시도해 주세요."
        }
    }

    /// 화면의 task가 취소되면 스트림도 종료되어 Firestore listener가 해제된다.
    func observeNotifications(userId: String, service: any HomeNotificationService) async {
        notificationService = service
        notificationUserId = userId
        do {
            for try await values in service.observe(userId: userId) {
                try Task.checkCancellation()
                notifications = values.map { HomeNotificationDisplayData(notification: $0) }
            }
        } catch {
            if !Task.isCancelled {
                notificationErrorMessage = "알림을 불러오지 못했어요. 홈에 다시 들어와 주세요."
            }
        }
    }

    func openNotification(_ notification: HomeNotificationDisplayData) async -> HomeNotificationDestination? {
        guard !isOpeningNotification, let service = notificationService, let userId = notificationUserId else { return nil }
        isOpeningNotification = true
        defer { isOpeningNotification = false }
        do {
            let destination = try await service.destination(userId: userId, notification: notification)
            try await service.markRead(userId: userId, ids: [notification.id])
            try Task.checkCancellation()
            return destination
        } catch {
            if !Task.isCancelled {
                notificationErrorMessage = (error as? HomeNotificationError)?.localizedDescription
                    ?? "알림을 열지 못했어요. 잠시 후 다시 시도해 주세요."
            }
            return nil
        }
    }

    func importNewRooms(using loader: RoomDetailLoader) async throws {
        let details = try await loader.loadNewRooms(excluding: Set(rooms.map(\.id)))
        try Task.checkCancellation()
        for detail in details { applyDetail(detail) }
    }
}
