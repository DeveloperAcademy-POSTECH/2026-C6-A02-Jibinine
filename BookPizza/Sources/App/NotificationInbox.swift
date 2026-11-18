//
//  NotificationInbox.swift
//  BookPizza
//
//  Created by kosoobin on 11/3/26.
//

import Foundation
import Observation

/// 로그인 사용자의 앱 안 알림함 (users/{uid}/notifications 실시간 구독)
/// - MainTabView가 로그인 동안 한 번만 구독하고, 환경값으로 홈·교환독서 탭에 같이 내려준다
///   → 어느 탭에 있어도 새 알림을 받는다 (예전에는 홈 탭이 보일 때만 구독)
/// - 상단 알림 버튼(NotificationBellButton)의 목록·안 읽음 점, 입장 알림에 따른 방 갱신이 모두 이 목록을 본다
/// - "모두 지우기"는 서버 알림을 지우지 않고 이 기기의 목록에서만 숨긴다 (HomeNotificationVisibilityStore, 계정별)
@MainActor
@Observable
final class NotificationInbox {
    /// 최신순 알림 목록
    private(set) var notifications: [HomeNotificationDisplayData] = []
    /// 구독이 끊겼을 때 안내 문구 (MainTabView가 "다시 시도" 알럿으로 보여준다)
    var loadErrorMessage: String?

    /// 가장 최근에 새로 도착한 입장 알림 (홈·교환독서 탭이 이 값이 바뀌면 해당 방 카드를 다시 불러온다)
    private(set) var latestRoomJoinedEvent: RoomJoinedEvent?
    /// 가장 최근에 새로 도착한 대화의 장·댓글 알림 (열려 있는 방 상세가 이 값이 바뀌면 상세를 다시 불러온다)
    private(set) var latestDiscussionActivityEvent: DiscussionActivityEvent?
    /// 이번 구독 갱신에서 새로 들어온 미읽음 알림 (홈 VoiceOver 안내용)
    private(set) var latestUnreadArrivalIDs: Set<String> = []
    /// 지금까지 받은 알림 ID. 처음 받은 목록(기존 알림)은 "새 알림"으로 보지 않기 위한 기준
    /// - nil: 아직 첫 목록을 받기 전
    @ObservationIgnored private var knownNotificationIDs: Set<String>? // 지금까지 본 알림 ID

    /// 이 기기에서 목록에서 지운 알림 ID (서버 알림과 읽음 상태는 그대로)
    private(set) var hiddenNotificationIDs: Set<String> = []
    @ObservationIgnored private let visibility: HomeNotificationVisibilityStore

    /// 알림 목록에 보여줄 알림 (지운 것 제외, 최신순)
    var visibleNotifications: [HomeNotificationDisplayData] {
        notifications.filter { !hiddenNotificationIDs.contains($0.id) }
    }

    /// 알림 버튼의 점 표시·VoiceOver 개수
    /// - 지운 알림은 읽음 상태가 그대로라서 세지 않는다 (지웠는데 점이 계속 남지 않게)
    var unreadCount: Int {
        visibleNotifications.filter { !$0.isRead }.count
    }

    /// 이 방의 안 읽은 알림 개수 (방 상세가 떠 있는 동안 새 알림이 오면 다시 읽음 처리하는 데 씀)
    func unreadCount(inRoom roomId: String) -> Int {
        notifications.filter { $0.roomId == roomId && !$0.isRead }.count
    }

    let userId: String
    @ObservationIgnored private let service: any HomeNotificationService // 관찰대상이 아니라서 불필요한 추적에서 없앰

    // 의존성 주입
    /// - visibility: 지운 알림 기록. 이 계정에서 전에 지운 알림을 처음부터 숨긴다
    init(
        userId: String,
        service: any HomeNotificationService,
        visibility: HomeNotificationVisibilityStore = HomeNotificationVisibilityStore()
    ) {
        self.userId = userId
        self.service = service
        self.visibility = visibility
        hiddenNotificationIDs = visibility.hiddenIDs(userId: userId)
    }

    /// 실시간 구독. 부른 쪽의 task가 취소되면 스트림이 끝나면서 Firestore listener도 해제된다
    func observe() async {
        loadErrorMessage = nil
        // 다시 구독하면 첫 목록부터 다시 기준을 잡는다
        knownNotificationIDs = nil
        latestUnreadArrivalIDs = []
        var knownServerIDs: Set<String>?
        do {
            for try await snapshot in service.observe(userId: userId) {
                try Task.checkCancellation()
                let values = snapshot.notifications
                notifications = values.map { HomeNotificationDisplayData(notification: $0) }
                detectNewNotifications(in: values)
                if !snapshot.isFromCache {
                    // 캐시에서 빠져 있던 기존 알림을 읽지 않도록 첫 서버 목록을 기준으로 삼는다.
                    if let knownServerIDs {
                        let arrivalIDs = Set(values.filter { !$0.isRead && !knownServerIDs.contains($0.id) }.map(\.id))
                        if !arrivalIDs.isEmpty { latestUnreadArrivalIDs = arrivalIDs }
                    }
                    knownServerIDs = Set(values.map(\.id))
                }
            }
        } catch {
            if !Task.isCancelled {
                loadErrorMessage = String(localized: "알림을 불러오지 못했어요. 네트워크 연결을 확인해 주세요.")
            }
        }
    }

    /// 이번 목록에서 처음 보는 알림이 있으면 종류별로 이벤트를 만든다
    /// - 입장 알림 → latestRoomJoinedEvent (방 카드·상세의 멤버 갱신)
    /// - 대화의 장·댓글 알림 → latestDiscussionActivityEvent (열려 있는 방 상세의 대화 갱신)
    /// - 첫 목록(앱을 켰을 때 이미 있던 알림)은 기준만 잡고 이벤트를 만들지 않는다 → 시작하자마자 모든 방을 다시 불러오지 않게
    /// - 읽음 처리·삭제처럼 ID가 새로 생기지 않는 변화는 무시한다
    private func detectNewNotifications(in values: [HomeNotification]) {
        let currentIDs = Set(values.map(\.id))
        defer { knownNotificationIDs = currentIDs }
        guard let knownNotificationIDs else { return }

        let newNotifications = values.filter { !knownNotificationIDs.contains($0.id) }
        guard !newNotifications.isEmpty else { return }

        let joinedRoomIDs = Set(newNotifications.filter { $0.kind == .roomJoined }.map(\.roomId))
        if !joinedRoomIDs.isEmpty {
            latestRoomJoinedEvent = RoomJoinedEvent(roomIDs: joinedRoomIDs)
        }
        let discussionRoomIDs = Set(newNotifications.filter { $0.kind != .roomJoined }.map(\.roomId))
        if !discussionRoomIDs.isEmpty {
            latestDiscussionActivityEvent = DiscussionActivityEvent(roomIDs: discussionRoomIDs)
        }
    }

    /// 읽음 처리 (서버에 반영되면 구독으로 목록도 바뀐다)
    func markRead(ids: [String]) async throws {
        guard !ids.isEmpty else { return }
        try await service.markRead(userId: userId, ids: ids)
    }

    /// 방에 들어갔을 때 그 방의 안 읽은 알림을 모두 읽음 처리 → 알림 목록에서도 읽음으로 바뀌고 알림 버튼의 점이 꺼진다
    func markRoomAsRead(_ roomId: String) async throws {
        let ids = notifications.filter { $0.roomId == roomId && !$0.isRead }.map(\.id)
        try await markRead(ids: ids)
    }

    /// 알림을 눌렀을 때 이동할 곳 (방·대화가 아직 있는지 서버에서 확인)
    func destination(for notification: HomeNotificationDisplayData) async throws -> HomeNotificationDestination {
        try await service.destination(userId: userId, notification: notification)
    }

    /// 알림 열기: 갈 곳을 확인하고 읽음 처리한 뒤 갈 곳을 돌려준다
    func open(_ notification: HomeNotificationDisplayData) async throws -> HomeNotificationDestination {
        let destination = try await destination(for: notification)
        try await markRead(ids: [notification.id])
        return destination
    }

    /// 목록에 보이는 알림을 모두 읽음 처리
    func markAllAsRead() async throws {
        try await markRead(ids: visibleNotifications.filter { !$0.isRead }.map(\.id))
    }

    /// 목록에 보이는 알림을 이 기기에서 모두 지운다 (서버 알림·읽음 상태는 그대로, 새로 오는 알림은 계속 보임)
    func hideAll() {
        let ids = Set(visibleNotifications.map(\.id))
        guard !ids.isEmpty else { return }
        hiddenNotificationIDs.formUnion(ids)
        visibility.hide(ids: ids, userId: userId)
    }
}

/// 새 입장 알림이 도착한 방들 (같은 방에 또 와도 매번 다른 이벤트가 되도록 id를 둔다)
nonisolated struct RoomJoinedEvent: Equatable, Sendable {
    let id = UUID()
    let roomIDs: Set<String>
}

/// 새 대화의 장·댓글 알림이 도착한 방들 (같은 방에 또 와도 매번 다른 이벤트가 되도록 id를 둔다)
nonisolated struct DiscussionActivityEvent: Equatable, Sendable {
    let id = UUID()
    let roomIDs: Set<String>
}
