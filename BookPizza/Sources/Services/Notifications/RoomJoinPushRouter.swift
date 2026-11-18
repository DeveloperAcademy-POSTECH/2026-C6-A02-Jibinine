//
//  RoomJoinPushRouter.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/26/26.
//

import Foundation
import Observation

/// 방 입장 푸시를 누른 요청. 같은 알림을 다시 눌러도 별도의 요청으로 구분한다.
nonisolated struct RoomJoinPushRequest: Identifiable, Equatable, Sendable {
    let id: UUID
    let notificationId: String
    let roomId: String
    let recipientId: String

    init?(userInfo: [AnyHashable: Any]) {
        guard userInfo["type"] as? String == "roomJoined",
              let notificationId = userInfo["notificationId"] as? String,
              let roomId = userInfo["roomId"] as? String,
              let recipientId = userInfo["recipientId"] as? String,
              [notificationId, roomId, recipientId].allSatisfy(Self.isValidID)
        else { return nil }

        id = UUID()
        self.notificationId = notificationId
        self.roomId = roomId
        self.recipientId = recipientId
    }

    private static func isValidID(_ value: String) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && value != "." && value != ".."
            && !value.contains("/")
            && value.utf8.count <= 1_500
    }
}

@MainActor
protocol RoomJoinPushDestinationResolving {
    func roomID(for request: RoomJoinPushRequest) async throws -> String
}

/// 로그인과 화면 준비를 기다리는 푸시 요청을 보관하고, 검증된 방만 연다.
@MainActor
@Observable
final class RoomJoinPushRouter {
    private(set) var pendingRequest: RoomJoinPushRequest?
    var errorMessage: String?
    private var deferrals: Set<UUID> = []

    var isDeferred: Bool { !deferrals.isEmpty }

    func beginDeferring(_ id: UUID) {
        deferrals.insert(id)
    }

    func endDeferring(_ id: UUID) {
        deferrals.remove(id)
    }

    func receive(_ request: RoomJoinPushRequest) {
        pendingRequest = request
        errorMessage = nil
    }

    func clear() {
        pendingRequest = nil
        errorMessage = nil
    }

    func openRoom(
        userId: String,
        using resolver: any RoomJoinPushDestinationResolving
    ) async -> String? {
        guard !Task.isCancelled, !isDeferred, let request = pendingRequest else { return nil }
        guard request.recipientId == userId else {
            clear()
            return nil
        }

        do {
            let roomId = try await resolver.roomID(for: request)
            // 검증 중 새 알림이 선택됐다면 이전 결과로 화면이나 오류를 바꾸지 않는다.
            guard !Task.isCancelled, !isDeferred,
                  pendingRequest?.id == request.id else { return nil }
            pendingRequest = nil
            errorMessage = nil
            return roomId
        } catch {
            guard !Task.isCancelled, !isDeferred, !(error is CancellationError),
                  pendingRequest?.id == request.id else { return nil }
            pendingRequest = nil
            let description = (error as? any LocalizedError)?.errorDescription
            errorMessage = description.flatMap {
                $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0
            } ?? String(localized: "방 정보를 불러오지 못했어요. 잠시 후 다시 시도해 주세요.")
            return nil
        }
    }
}
