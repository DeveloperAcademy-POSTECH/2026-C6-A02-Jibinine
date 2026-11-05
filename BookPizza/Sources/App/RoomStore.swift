//
//  RoomStore.swift
//  BookPizza
//
//  Created by kosoobin on 11/4/26.
//

import Foundation
import Observation

/// 로그인 사용자가 참여한 방 목록 (홈·교환독서 탭이 같이 쓰는 저장소). 내가 참여한 방 목록을 앱 전체에서 하나만 들고 있는 저장소
/// - 예전에는 두 탭이 같은 loadRooms()를 각자 불러서 요청이 두 번 나가고, 한쪽 변경이 다른 쪽에 반영되지 않았다
/// - MainTabView가 로그인 동안 하나만 만들고 환경값으로 내려준다 (NotificationInbox와 같은 방식)
/// - 화면별 기능(홈의 방 선택, 교환독서의 검색·필터)은 각 ViewModel에 남기고, 방 데이터만 여기서 관리한다
@MainActor // 값은 항상 메인스레드에서 바뀜
@Observable
final class RoomStore {
    /// 내가 참여한 방 상세 (fetchRooms 순서: 시작일 최신순)
    /// private(set) 이라서 밖에서 읽기만 함. 바꾸는 건 저장소 함수 뿐.
    private(set) var details: [RoomDetailDisplayData] = []
    /// 첫 조회 / 재갱신 / 실패 상태 (두 탭의 로딩·재시도 화면이 같이 본다)
    private(set) var loadState = ListLoadState()
    /// 방 하나를 서버에서 다시 받아 반영했을 때 바뀐다 (열려 있는 방 상세가 같은 정보로 맞추는 데 씀)
    private(set) var latestReloadedRoom: ReloadedRoomEvent?

    let userId: String // 누구의 방 목록인지
    @ObservationIgnored private let loader: RoomDetailLoader
    /// 진행 중인 전체 조회. 두 탭이 동시에 불러도 요청은 한 번만 나가고 같은 결과를 기다린다
    @ObservationIgnored private var inFlightReload: Task<[RoomDetailDisplayData], Error>?

    init(userId: String, loader: RoomDetailLoader) {
        self.userId = userId
        self.loader = loader
    }

    // MARK: - 전체 조회

    /// 아직 한 번도 성공하지 않았으면 불러온다 (탭에 처음 들어올 때)
    func loadIfNeeded() async throws {
        guard !loadState.hasLoadedContent else { return } // 이미 성공했으면 아무것도 안함
        try await reload()
    }

    /// 내 방 전체를 다시 불러와 교체한다 (당겨서 새로고침, 다시 시도)
    /// - 이미 불러오는 중이면 새로 요청하지 않고 그 결과를 같이 기다린다
    /// - 부른 화면이 사라져 취소돼도 조회 자체는 끝까지 진행해 결과를 저장한다 (다른 탭이 쓰므로)
    func reload() async throws {
        if let inFlightReload {
            _ = try await inFlightReload.value
            return
        }

        let requestID = loadState.begin()
        let loader = loader
        let task = Task { try await loader.loadRooms() } // Task로 만든 작업은 부른 쪽이 취소돼도 끝까지 진행함.
        inFlightReload = task
        defer { inFlightReload = nil } // 끝나면 비우기. 성공하든 실패하든 함수가 끝날 때 진행 중인 작업 없음으로 돌려놓음.

        // 결과 저장
        do {
            let loaded = try await task.value
            guard loadState.isCurrent(requestID) else { return } // isCurrent 확인은 오래된 걸로 덮어쓰지 않기 위한 안전 장치
            details = loaded // 통째로 넣고 로딩 완료로 표시
            loadState.finish(requestID)
        } catch {
            loadState.fail(requestID, isCancelled: error is CancellationError)
            throw error
        }
    }

    /// 목록에 없는 새 방만 가져와 맨 앞에 추가한다 (방 만들기 화면을 X로 닫았을 때)
    func importNewRooms() async throws {
        let newDetails = try await loader.loadNewRooms(excluding: Set(details.map(\.id))) // Set으로 바꾸는 이유: 포함 되어있는지 검사가 배열보다 빠름
        for detail in newDetails { apply(detail) }
    }

    // MARK: - 방 하나

    /// 방 하나만 다시 불러와 반영한다 (책 읽기에서 돌아왔을 때, 새 입장 알림이 왔을 때)
    /// - 목록에 없는 방은 무시한다 (이미 나간 방이 다시 생기지 않게)
    func reloadRoom(_ roomId: String) async throws {
        guard details.contains(where: { $0.id == roomId }) else { return } // 목록에 없는 방은 아예 불러오지 않음
        let detail = try await PerformanceSignpost.measureLoading("RoomStoreReloadRoom") {
            try await loader.loadDetail(roomId: roomId)
        }
        // 불러오는 사이 방을 나갔으면 반영하지 않는다
        guard details.contains(where: { $0.id == roomId }) else { return } // 기다리는 사이에 사용자가 나간다면? 그래서 한 번 더 확인
        apply(detail)
        latestReloadedRoom = ReloadedRoomEvent(roomId: roomId)
    }

    /// 저장소에 있는 방 상세 (없으면 nil)
    func detail(for roomId: String) -> RoomDetailDisplayData? {
        details.first { $0.id == roomId }
    }

    /// 상세에서 새로 받은 정보를 반영한다. 목록에 없으면(방금 만들거나 참여한 방) 맨 앞에 추가
    func apply(_ detail: RoomDetailDisplayData) {
        if let index = details.firstIndex(where: { $0.id == detail.id }) {
            details[index] = detail // 있으면 교체
        } else {
            details.insert(detail, at: 0) // 없으면 맨 앞에 추가. 목록이 시작일 최신순이라서
        }
        loadState.markContentAvailable()
    }

    /// 방 상세에서 이름을 바꿨을 때 (서버 저장은 상세 화면이 이미 함)
    func updateRoomName(roomId: String, name: String) {
        guard let index = details.firstIndex(where: { $0.id == roomId }) else { return }
        details[index].name = name
    }

    /// 방 상세에서 내 토핑(캐릭터)을 바꿨을 때
    func updateCharacter(roomId: String, userId: String, character: RoomCardCharacter) {
        guard let roomIndex = details.firstIndex(where: { $0.id == roomId }),
              let memberIndex = details[roomIndex].members.firstIndex(where: { $0.userId == userId })
        else { return }
        details[roomIndex].members[memberIndex].character = character
    }

    /// 방을 나갔을 때
    func remove(roomId: String) {
        details.removeAll { $0.id == roomId }
    }
}

/// 저장소가 서버에서 다시 받아 반영한 방 (같은 방이 또 갱신돼도 매번 다른 이벤트가 되도록 id를 둔다)
nonisolated struct ReloadedRoomEvent: Equatable, Sendable {
    let id = UUID()
    let roomId: String
}
