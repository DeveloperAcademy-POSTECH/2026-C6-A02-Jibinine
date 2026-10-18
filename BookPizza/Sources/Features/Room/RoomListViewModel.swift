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
    }

    func updateRoomName(roomId: String, name: String) {
        guard let index = cards.firstIndex(where: { $0.id == roomId }) else { return }
        cards[index].name = name
        savedRoomNames[roomId] = name
    }

    /// 상세 재진입에도 저장한 이름을 사용한다. 새 목록 조회 결과를 받으면 변경값을 초기화한다.
    func applyingSavedRoomName(to detail: RoomDetailDisplayData) -> RoomDetailDisplayData {
        guard let name = savedRoomNames[detail.id] else { return detail }
        var updatedDetail = detail
        updatedDetail.name = name
        return updatedDetail
    }

    func removeRoom(roomId: String) {
        cards.removeAll { $0.id == roomId }
        savedRoomNames.removeValue(forKey: roomId)
    }
}
