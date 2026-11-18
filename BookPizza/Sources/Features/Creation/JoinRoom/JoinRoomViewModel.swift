//
//  JoinRoomViewModel.swift
//  BookPizza
//
//  Created by kosoobin on 10/19/26.
//

import Foundation
import Observation

/// 초대 코드로 방을 찾고, 입장할 수 있는 방인지 확인
/// - 통과한 방은 토핑 선택(RoomToppingSelectionViewModel .join)으로 넘김
/// - 인원·중복 입장은 joinRoom에서 한 번 더 확인함 (확인 후 입장 전 사이에 바뀔 수 있음)

// 왜 입장 전에 또 확인하냐?
// -> joinRoom에서도 확인하긴 하는데 그때는 방에 입장하고 토핑 다 고른 뒤에야 가득 찬 방이라는 안내를 받게 됨.. 
@MainActor
@Observable
final class JoinRoomViewModel {
    /// 입장할 수 없는 이유
    enum Rejection: Equatable {
        /// 없는 코드
        case notFound
        /// 전원 완독한 방
        case finished
        /// 이미 참여 중인 방
        case alreadyJoined
        /// 인원 마감 (Room.maxMembers)
        case full
        /// 네트워크 등 그 밖의 오류
        case unknown

        var message: String {
            switch self {
            case .notFound: String(localized: "초대코드를 다시 확인해 주세요.")
            case .finished: String(localized: "이미 완독한 방이에요.")
            case .alreadyJoined: String(localized: "이미 참여 중인 방이에요.")
            case .full: String(localized: "참여 인원이 가득 찬 방이에요.")
            case .unknown: String(localized: "방을 찾지 못했어요. 네트워크 연결을 확인하고 다시 시도해 주세요.")
            }
        }

        /// 코드를 다시 입력하면 해결될 수 있는 경우 (오타, 일시적인 네트워크 오류)
        var allowsRetry: Bool {
            self == .notFound || self == .unknown
        }
    }

    // MARK: - View State

    /// 입력 중인 코드 (입력 즉시 대문자·허용 문자·6자리로 정리)
    var code = "" {
        didSet { // 호출 되자마자 변경. 소문자->대문자, 허용 안되는 글자 제거, 6자리만. 정규화
            let normalized = InviteCode.normalize(code)
            if code != normalized {
                code = normalized
            }
        }
    }
    /// 방 확인 중 (중복 요청 방지, 로딩 표시)
    private(set) var isChecking = false
    /// 마지막으로 거절된 이유 (알럿 표시용)
    private(set) var rejection: Rejection?

    var canSubmit: Bool {
        InviteCode.isComplete(code) && !isChecking
    }

    // MARK: - Dependencies

    private let userID: AppUser.ID
    private let roomService: any RoomService

    init(userID: AppUser.ID, roomService: any RoomService) {
        self.userID = userID
        self.roomService = roomService
    }

    convenience init(userID: AppUser.ID, services: AppServices) {
        self.init(userID: userID, roomService: services.room)
    }

    // MARK: - Actions

    /// 코드로 방을 찾고 입장 가능 여부 확인. 입장 가능하면 그 방, 아니면 nil (이유는 rejection)
    func checkRoom() async -> Room? {
        guard !isChecking else { return nil }
        // 다이얼로그 버튼은 비활성화가 안 될 수도 있어서, 6자리가 아니면 여기서 한 번 더 막음
        guard InviteCode.isComplete(code) else {
            rejection = .notFound
            return nil
        }
        let code = self.code  // await 중 입력이 바뀌어도 보낸 코드 기준으로 판단
        isChecking = true
        rejection = nil
        defer { isChecking = false }

        do {
            let room = try await roomService.fetchRoom(code: code) // 방 찾기
            if let reason = try await rejectionReason(for: room) {
                rejection = reason
                return nil
            }
            return room
        } catch is CancellationError {
            return nil
        } catch ServiceError.notFound { // 방 없으면 notFound
            rejection = .notFound
            return nil
        } catch {
            rejection = .unknown
            return nil
        }
    }

    /// 알럿을 닫은 뒤 다시 입력할 수 있게 초기화 (입력한 코드는 유지)
    func dismissRejection() {
        rejection = nil
    }

    /// 입력 초기화 (다이얼로그를 새로 열 때)
    func reset() {
        code = ""
        rejection = nil
    }

    // MARK: - Private

    /// 찾은 방에 들어갈 수 없는 이유. 들어갈 수 있으면 nil
    private func rejectionReason(for room: Room) async throws -> Rejection? {
        // 완독한 방은 참여자를 볼 필요 없음
        guard room.status != .finished else { return .finished } // 완독한 방이면 거기서 멈추고 참여자는 조회하지 않음

        let participants = try await roomService.fetchParticipants(roomId: room.id)
        // 내가 들어가 있는 방이면 꽉 찼어도 "이미 참여 중"이 더 정확함
        if participants.contains(where: { $0.userId == userID }) {
            return .alreadyJoined
        }
        if participants.count >= Room.maxMembers {
            return .full
        }
        return nil
    }
}
