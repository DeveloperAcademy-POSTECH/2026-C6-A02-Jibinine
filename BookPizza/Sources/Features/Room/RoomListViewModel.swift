//
//  RoomListViewModel.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/12/26.
//

import Foundation
import Observation

/// 교환독서 탭의 방 목록과 검색·필터 상태를 관리한다.
/// - 방 목록과 로딩 상태는 공용 저장소(RoomStore)에서 가져온다. 이 뷰모델은 검색·필터만 직접 가진다
/// - Preview처럼 저장소를 연결하지 않으면 직접 넣은 목록(localCards)을 쓴다
@MainActor
@Observable
final class RoomListViewModel {
    /// 공용 방 저장소 (MainTabView가 환경값으로 내려줌. 홈 탭과 같은 객체)
    private var store: RoomStore?
    /// 저장소가 없을 때(프리뷰) 직접 넣은 카드와 로딩 상태
    private var localCards: [RoomCardDisplayData]
    private var localLoadState: ListLoadState
    /// 프리뷰 상세 재진입 시 바꾼 이름·토핑을 유지하기 위한 값 (저장소 경로에서는 저장소가 바로 갱신하므로 안 씀)
    private var savedRoomNames: [String: String] = [:]
    private var savedCharacters: [String: [String: RoomCardCharacter]] = [:]
    var searchText = ""
    var selectedFilter: RoomListFilter = .all

    /// 교환독서 탭은 모든 상태의 방을 보여준다. 안 읽은 알림 표시는 RoomListView가 알림함 기준으로 덮어쓴다
    var cards: [RoomCardDisplayData] {
        guard let store else { return localCards }
        return store.details.map { RoomCardDisplayData(detail: $0) }
    }

    /// 첫 조회 / 재갱신 / 실패 상태 (홈 탭과 같은 상태를 본다)
    var loadState: ListLoadState {
        store?.loadState ?? localLoadState
    }

    var hasSearchText: Bool {
        !searchQuery.isEmpty
    }

    /// 주입된 목록의 순서를 유지하면서 선택한 상태와 검색어를 함께 적용한다.
    var visibleCards: [RoomCardDisplayData] {
        let query = searchQuery
        let filter = selectedFilter
        return cards.filter { card in
            filter.includes(card.status) && (
                query.isEmpty
                || card.name.localizedStandardContains(query)
                || card.bookTitle.localizedStandardContains(query)
            )
        }
    }

    private var searchQuery: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    init(cards: [RoomCardDisplayData]? = nil) {
        // 미조회와, 조회 결과가 0개인 상태를 구분한다.
        localCards = cards ?? []
        localLoadState = ListLoadState(hasLoadedContent: cards != nil)
    }

    /// 공용 방 저장소 연결 (RoomNavigationView가 환경값으로 받은 저장소를 넘겨준다)
    func connect(_ store: RoomStore) {
        guard self.store !== store else { return }
        self.store = store
    }

    /// 내 방 목록을 불러온다 (fetchRooms 순서: 시작일 최신순)
    /// - reload: false면 처음 한 번만(홈 탭이 이미 불러왔으면 바로 끝남), true면 전체 다시 조회
    func loadRooms(using loader: RoomDetailLoader, reload: Bool) async throws {
        if let store {
            if reload {
                try await store.reload()
            } else {
                try await store.loadIfNeeded()
            }
            return
        }

        // 저장소가 없으면 기존처럼 직접 불러온다
        let requestID = localLoadState.begin()
        do {
            let details = try await loader.loadRooms()
            try Task.checkCancellation()
            guard localLoadState.isCurrent(requestID) else { throw CancellationError() }
            updateCards(details.map { detail in
                RoomCardDisplayData(
                    detail: detail,
                    hasUnreadNotifications: localCards.first(where: { $0.id == detail.id })?.hasUnreadNotifications ?? false
                )
            })
            localLoadState.finish(requestID)
        } catch {
            guard localLoadState.isCurrent(requestID) else { throw CancellationError() }
            localLoadState.fail(requestID, isCancelled: error is CancellationError || Task.isCancelled)
            throw error
        }
    }

    /// 상세에서 새로 불러온 정보를 반영한다. 목록에 없으면(방금 만들거나 참여한 방) 맨 앞에 추가
    /// - 저장소에 넣으면 홈 카드도 같이 바뀐다
    func applyDetail(_ detail: RoomDetailDisplayData) {
        if let store {
            store.apply(detail)
            return
        }
        let index = localCards.firstIndex(where: { $0.id == detail.id })
        let card = RoomCardDisplayData(
            detail: detail,
            hasUnreadNotifications: index.map { localCards[$0].hasUnreadNotifications } ?? false
        )
        if let index {
            localCards[index] = card
        } else {
            localCards.insert(card, at: 0)
        }
        localLoadState.markContentAvailable()
    }

    /// 프리뷰용: 저장소 없이 직접 넣은 목록으로 바꾼다
    func updateCards(_ cards: [RoomCardDisplayData]) {
        localCards = cards
        savedRoomNames = [:]
        savedCharacters = [:]
        localLoadState.markContentAvailable()
    }

    func updateRoomName(roomId: String, name: String) {
        if let store {
            store.updateRoomName(roomId: roomId, name: name)
            return
        }
        guard let index = localCards.firstIndex(where: { $0.id == roomId }) else { return }
        localCards[index].name = name
        savedRoomNames[roomId] = name
    }

    func updateCharacter(roomId: String, userId: String, character: RoomCardCharacter) {
        if let store {
            store.updateCharacter(roomId: roomId, userId: userId, character: character)
            return
        }
        guard let roomIndex = localCards.firstIndex(where: { $0.id == roomId }),
              let memberIndex = localCards[roomIndex].members.firstIndex(where: { $0.id == userId }) else { return }
        localCards[roomIndex].members[memberIndex].character = character
        savedCharacters[roomId, default: [:]][userId] = character
    }

    /// 프리뷰 상세 재진입에도 저장한 이름과 토핑을 사용한다. 새 목록을 받으면 변경값을 초기화한다.
    func applyingSavedChanges(to detail: RoomDetailDisplayData) -> RoomDetailDisplayData {
        var updatedDetail = detail
        if let name = savedRoomNames[detail.id] {
            updatedDetail.name = name
        }
        if let characters = savedCharacters[detail.id] {
            for index in updatedDetail.members.indices {
                if let character = characters[updatedDetail.members[index].userId] {
                    updatedDetail.members[index].character = character
                }
            }
        }
        return updatedDetail
    }

    func removeRoom(roomId: String) {
        if let store {
            store.remove(roomId: roomId)
            return
        }
        localCards.removeAll { $0.id == roomId }
        savedRoomNames.removeValue(forKey: roomId)
        savedCharacters.removeValue(forKey: roomId)
    }
}
