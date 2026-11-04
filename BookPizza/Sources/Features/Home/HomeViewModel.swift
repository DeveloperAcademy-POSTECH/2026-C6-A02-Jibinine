//
//  HomeViewModel.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

import Foundation
import Observation

/// 홈에서 선택할 방·완독한 방과 사용자가 선택한 방을 관리한다.
/// - 방 목록과 로딩 상태는 공용 저장소(RoomStore)에서 가져온다. 홈은 "어떤 방을 보여줄지"만 정한다
/// - 프리뷰처럼 저장소를 연결하지 않으면 직접 넣은 목록(localRooms)을 쓴다
@MainActor
@Observable
final class HomeViewModel {
    /// 공용 방 저장소 (MainTabView가 환경값으로 내려줌. 교환독서 탭과 같은 객체)
    private var store: RoomStore? // room, loadState, selectedRoomId를 저장하지 않고, 쓸 때마다 저장소에서 계산하는 값으로 바꿈.
    /// 저장소가 없을 때(프리뷰) 직접 넣은 방과 로딩 상태
    private var localRooms: [RoomCardDisplayData]
    private var localLoadState: ListLoadState
    private var localBookIdsByRoom: [String: String] = [:]
    /// 사용자가 직접 고른 진행 중인 방. 완독되거나 사라지면 selectedRoomId가 다른 진행 중인 방으로 바뀐다
    private var preferredRoomId: String?
    var notificationErrorMessage: String?
    private(set) var isOpeningNotification = false
    /// 앱 단위 알림함 (MainTabView가 구독). 프리뷰처럼 연결하지 않으면 localNotifications를 쓴다
    private var inbox: NotificationInbox?
    /// 알림함이 없을 때(프리뷰) 직접 넣은 알림
    private var localNotifications: [HomeNotificationDisplayData]

    /// 홈 알림 목록. 실제 앱에서는 알림함의 실시간 목록을 그대로 보여준다
    var notifications: [HomeNotificationDisplayData] {
        inbox?.notifications ?? localNotifications
    }

    /// 홈에 보여줄 방 (진행 중 + 완독). 저장소의 방이 바뀌면 자동으로 다시 계산된다
    var rooms: [RoomCardDisplayData] {
        guard let store else { return localRooms }
        return store.details
            .filter { $0.status == .reading || $0.status == .finished }
            .map { RoomCardDisplayData(detail: $0) }
    }

    /// 첫 조회 / 재갱신 / 실패 상태 (교환독서 탭과 같은 상태를 본다)
    var loadState: ListLoadState {
        store?.loadState ?? localLoadState
    }

    /// 전체 방은 피자·알림에 유지하고, 상단에서 선택할 방만 진행 중인 방으로 제한한다.
    var readingRooms: [RoomCardDisplayData] {
        rooms.filter { $0.status == .reading }
    }

    var completedRooms: [RoomCardDisplayData] {
        rooms.filter { $0.status == .finished }
    }

    /// 직접 고른 진행 중인 방을 유지한다. 완독되거나 사라지면 다른 진행 중인 방을 선택한다.
    /// - 목록이 저장소에서 바뀌어도 따로 맞춰 줄 필요 없이, 읽을 때마다 지금 목록 기준으로 정한다
    var selectedRoomId: String? {
        let candidates = readingRooms
        if let preferredRoomId, candidates.contains(where: { $0.id == preferredRoomId }) {
            return preferredRoomId
        }
        return candidates.first?.id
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
        localRooms = (roomsByRecentReading ?? []).filter { $0.status == .reading || $0.status == .finished }
        localLoadState = ListLoadState(hasLoadedContent: roomsByRecentReading != nil)
        localNotifications = notifications
    }

    func selectRoom(id: String) {
        guard readingRooms.contains(where: { $0.id == id }) else { return }
        preferredRoomId = id
    }

    /// 공용 방 저장소 연결 (HomeNavigationView가 환경값으로 받은 저장소를 넘겨준다)
    func connect(_ store: RoomStore) {
        guard self.store !== store else { return }
        self.store = store
    }

    /// 프리뷰용: 저장소 없이 직접 넣은 목록으로 바꾼다
    func updateRooms(roomsByRecentReading: [RoomCardDisplayData]) {
        localRooms = roomsByRecentReading.filter { $0.status == .reading || $0.status == .finished }
        localBookIdsByRoom = localBookIdsByRoom.filter { roomId, _ in localRooms.contains { $0.id == roomId } }
        localLoadState.markContentAvailable()
    }

    /// 내 방 목록을 불러온다
    /// - reload: false면 처음 한 번만(다른 탭이 이미 불러왔으면 바로 끝남), true면 전체 다시 조회
    /// - 저장소가 있으면 저장소가 불러오고, 두 탭이 동시에 불러도 요청은 한 번만 나간다
    func loadRooms(using loader: RoomDetailLoader, reload: Bool) async throws {
        if let store {
            if reload {
                try await store.reload()
            } else {
                try await store.loadIfNeeded()
            }
            return
        }

        // 프리뷰처럼 저장소가 없으면 기존처럼 직접 불러온다
        let requestID = localLoadState.begin()
        do {
            let details = try await loader.loadRooms()
            try Task.checkCancellation()
            guard localLoadState.isCurrent(requestID) else { throw CancellationError() }
            updateRooms(roomsByRecentReading: details.map { RoomCardDisplayData(detail: $0) })
            for detail in details {
                localBookIdsByRoom[detail.id] = detail.bookId
            }
            localLoadState.finish(requestID)
        } catch {
            // 새 요청이 시작됐다면 이전 응답·실패로 현재 화면 상태를 바꾸지 않는다.
            guard localLoadState.isCurrent(requestID) else { throw CancellationError() }
            localLoadState.fail(requestID, isCancelled: error is CancellationError || Task.isCancelled)
            throw error
        }
    }

    /// 상세를 열었을 때 받은 최신 정보를 반영한다. (저장소에 넣으면 교환독서 카드도 같이 바뀐다)
    func applyDetail(_ detail: RoomDetailDisplayData) {
        if let store {
            store.apply(detail)
            return
        }
        localBookIdsByRoom[detail.id] = detail.bookId
        let card = RoomCardDisplayData(detail: detail)
        if let index = localRooms.firstIndex(where: { $0.id == detail.id }) {
            localRooms[index] = card
        } else {
            localRooms.append(card)
        }
        localLoadState.markContentAvailable()
    }

    func updateRoomName(roomId: String, name: String) {
        if let store {
            store.updateRoomName(roomId: roomId, name: name)
        } else if let index = localRooms.firstIndex(where: { $0.id == roomId }) {
            localRooms[index].name = name
        }
        // 서버 알림에는 보낼 때의 방 이름이 저장돼 있어 그대로 둔다 (프리뷰 알림만 바꿈)
        for index in localNotifications.indices where localNotifications[index].roomId == roomId {
            localNotifications[index].roomName = name
        }
    }

    func updateCharacter(roomId: String, userId: String, character: RoomCardCharacter) {
        if let store {
            store.updateCharacter(roomId: roomId, userId: userId, character: character)
            return
        }
        guard let roomIndex = localRooms.firstIndex(where: { $0.id == roomId }),
              let memberIndex = localRooms[roomIndex].members.firstIndex(where: { $0.id == userId }) else { return }
        localRooms[roomIndex].members[memberIndex].character = character
    }

    func removeRoom(id: String) {
        if let store {
            store.remove(roomId: id)
        } else {
            localRooms.removeAll { $0.id == id }
            localBookIdsByRoom.removeValue(forKey: id)
        }
        // 서버 알림은 방 나가기 때 서버 함수가 지우고 구독으로 반영된다 (프리뷰 알림만 직접 지움)
        localNotifications.removeAll { $0.roomId == id }
    }

    func bookId(forRoom id: String) -> String? {
        if let store { return store.details.first { $0.id == id }?.bookId }
        return localBookIdsByRoom[id]
    }

    /// 알림은 선택한 방과 무관한 전체 목록을 전달한다. (알림함이 없는 프리뷰용)
    func updateNotifications(_ notifications: [HomeNotificationDisplayData]) {
        localNotifications = notifications
    }

    /// 앱 단위 알림함 연결 (HomeNavigationView가 환경값으로 받은 알림함을 넘겨준다)
    func connect(_ inbox: NotificationInbox) {
        guard self.inbox !== inbox else { return }
        self.inbox = inbox
    }

    /// 현재 홈에 전달된 전체 방의 알림을 읽음 처리한다. 이후 추가된 알림에는 적용하지 않는다.
    func markAllNotificationsAsRead() {
        let ids = notifications.filter { !$0.isRead }.map(\.id)
        guard let inbox else {
            // 알림함을 연결하지 않는 프리뷰에서는 기존 로컬 읽음 동작을 유지한다.
            for index in localNotifications.indices { localNotifications[index].isRead = true }
            return
        }
        Task {
            do { try await inbox.markRead(ids: ids) }
            catch { notificationErrorMessage = "알림을 읽음 처리하지 못했어요. 잠시 후 다시 시도해 주세요." }
        }
    }

    func openNotification(_ notification: HomeNotificationDisplayData) async -> HomeNotificationDestination? {
        guard !isOpeningNotification, let inbox else { return nil }
        isOpeningNotification = true
        defer { isOpeningNotification = false }
        do {
            let destination = try await inbox.destination(for: notification)
            try await inbox.markRead(ids: [notification.id])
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

    /// 방 만들기 화면을 X로 닫았을 때 새 방만 가져온다
    func importNewRooms(using loader: RoomDetailLoader) async throws {
        if let store {
            try await store.importNewRooms()
            return
        }
        let details = try await loader.loadNewRooms(excluding: Set(rooms.map(\.id)))
        try Task.checkCancellation()
        for detail in details { applyDetail(detail) }
    }
}
