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

    init(cards: [RoomCardDisplayData] = []) {
        self.cards = cards
    }

    // TODO: 로그인 사용자·Service 연결 후 조회한 방 정보를 표시 데이터로 변환해 전달한다.
    // TODO: Service 연결 전에 방 생성 즉시 reading으로 시작하고 참여 인원과 관계없이 읽을 수 있도록 공용 데이터 정책을 맞춘다.
    func updateCards(_ cards: [RoomCardDisplayData]) {
        self.cards = cards
        savedRoomNames = [:]
        savedCharacters = [:]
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
