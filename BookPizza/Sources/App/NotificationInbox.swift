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
/// - 홈 알림 목록, 방 카드의 종 표시, 입장 알림에 따른 방 갱신이 모두 이 목록을 본다
@MainActor
@Observable
final class NotificationInbox {
    /// 최신순 알림 목록
    private(set) var notifications: [HomeNotificationDisplayData] = []
    /// 구독이 끊겼을 때 안내 문구 (MainTabView가 "다시 시도" 알럿으로 보여준다)
    var loadErrorMessage: String?

    /// 안 읽은 알림이 하나라도 있는 방들 (교환독서 탭 방 카드의 종 표시)
    var unreadRoomIDs: Set<String> {
        Set(notifications.filter { !$0.isRead }.map(\.roomId))
    }

    /// 이 방의 안 읽은 알림 개수 (방 상세가 떠 있는 동안 새 알림이 오면 다시 읽음 처리하는 데 씀)
    func unreadCount(inRoom roomId: String) -> Int {
        notifications.filter { $0.roomId == roomId && !$0.isRead }.count
    }

    let userId: String
    @ObservationIgnored private let service: any HomeNotificationService // 관찰대상이 아니라서 불필요한 추적에서 없앰

    // 의존성 주입
    init(userId: String, service: any HomeNotificationService) {
        self.userId = userId
        self.service = service
    }

    /// 실시간 구독. 부른 쪽의 task가 취소되면 스트림이 끝나면서 Firestore listener도 해제된다
    func observe() async {
        loadErrorMessage = nil
        do {
            for try await values in service.observe(userId: userId) { // 스트림에서 값이 올 때까지 기다렸다가(await), 오면 반복문을 실행하고 다시 기다림. 스트림이 끝나지 않는 한 이 반복문은 계속 살아있어서 구독하는 동안 끝나지 않는 함수임.
                try Task.checkCancellation()
                notifications = values.map { HomeNotificationDisplayData(notification: $0) }
            }
        } catch {
            if !Task.isCancelled {
                loadErrorMessage = "알림을 불러오지 못했어요. 네트워크 연결을 확인해 주세요."
            }
        }
    }

    /// 읽음 처리 (서버에 반영되면 구독으로 목록도 바뀐다)
    func markRead(ids: [String]) async throws {
        guard !ids.isEmpty else { return }
        try await service.markRead(userId: userId, ids: ids)
    }

    /// 방에 들어갔을 때 그 방의 안 읽은 알림을 모두 읽음 처리 → 방 카드의 종이 꺼지고 홈 알림도 읽음으로 바뀐다
    func markRoomAsRead(_ roomId: String) async throws {
        let ids = notifications.filter { $0.roomId == roomId && !$0.isRead }.map(\.id)
        try await markRead(ids: ids)
    }

    /// 알림을 눌렀을 때 이동할 곳 (방·대화가 아직 있는지 서버에서 확인)
    func destination(for notification: HomeNotificationDisplayData) async throws -> HomeNotificationDestination {
        try await service.destination(userId: userId, notification: notification)
    }
}
