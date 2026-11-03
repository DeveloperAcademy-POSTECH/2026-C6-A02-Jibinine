//
//  RoomListViewModel.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/12/26.
//

import Foundation
import Observation

/// 방 목록의 표시 데이터를 보관한다. Preview에서는 네트워크 없이 데이터를 주입한다.
@MainActor
@Observable
final class RoomListViewModel {
    private(set) var cards: [RoomCardDisplayData]
    private(set) var loadState: ListLoadState
    var searchText = ""
    var selectedFilter: RoomListFilter = .all
    private var savedRoomNames: [String: String] = [:]
    private var savedCharacters: [String: [String: RoomCardCharacter]] = [:]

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
        self.cards = cards ?? []
        loadState = ListLoadState(hasLoadedContent: cards != nil)
    }

    /// 내 방 전체를 다시 불러와 교체한다 (fetchRooms 순서: 시작일 최신순)
    func reloadRooms(using loader: RoomDetailLoader) async throws {
        let requestID = loadState.begin()
        do {
            let details = try await loader.loadRooms()
            try Task.checkCancellation()
            guard loadState.isCurrent(requestID) else { throw CancellationError() }
            updateCards(details.map { detail in
                RoomCardDisplayData(
                    detail: detail,
                    hasUnreadNotifications: cards.first(where: { $0.id == detail.id })?.hasUnreadNotifications ?? false
                )
            })
            loadState.finish(requestID)
        } catch {
            guard loadState.isCurrent(requestID) else { throw CancellationError() }
            loadState.fail(requestID, isCancelled: error is CancellationError || Task.isCancelled)
            throw error
        }
    }

    /// 상세에서 새로 불러온 정보를 카드에 반영한다. 목록에 없으면(방금 만들거나 참여한 방) 맨 앞에 추가
    func applyDetail(_ detail: RoomDetailDisplayData) {
        let index = cards.firstIndex(where: { $0.id == detail.id })
        let card = RoomCardDisplayData(
            detail: detail,
            hasUnreadNotifications: index.map { cards[$0].hasUnreadNotifications } ?? false
        )
        if let index {
            cards[index] = card
        } else {
            cards.insert(card, at: 0)
        }
        loadState.markContentAvailable()
    }

    func updateCards(_ cards: [RoomCardDisplayData]) {
        self.cards = cards
        savedRoomNames = [:]
        savedCharacters = [:]
        loadState.markContentAvailable()
    }

    func updateRoomName(roomId: String, name: String) {
        guard let index = cards.firstIndex(where: { $0.id == roomId }) else { return }
        cards[index].name = name
        savedRoomNames[roomId] = name
    }

    func updateCharacter(roomId: String, userId: String, character: RoomCardCharacter) {
        guard let roomIndex = cards.firstIndex(where: { $0.id == roomId }),
              let memberIndex = cards[roomIndex].members.firstIndex(where: { $0.id == userId }) else { return }
        cards[roomIndex].members[memberIndex].character = character
        savedCharacters[roomId, default: [:]][userId] = character
    }

    /// 상세 재진입에도 저장한 이름과 토핑을 사용한다. 새 조회 결과를 받으면 변경값을 초기화한다.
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
        cards.removeAll { $0.id == roomId }
        savedRoomNames.removeValue(forKey: roomId)
        savedCharacters.removeValue(forKey: roomId)
    }
}
