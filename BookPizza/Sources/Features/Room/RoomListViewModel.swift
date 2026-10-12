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

    var hasSearchText: Bool {
        !searchQuery.isEmpty
    }

    /// 주입된 목록의 순서를 유지하면서 방 이름과 책 제목으로 검색한다.
    var visibleCards: [RoomCardDisplayData] {
        let query = searchQuery
        return cards.filter { card in
            query.isEmpty
                || card.name.localizedStandardContains(query)
                || card.bookTitle.localizedStandardContains(query)
        }
    }

    private var searchQuery: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    init(cards: [RoomCardDisplayData] = []) {
        self.cards = cards
    }

    // TODO: 로그인 사용자·Service 연결 후 조회한 방 정보를 표시 데이터로 변환해 전달한다.
    func updateCards(_ cards: [RoomCardDisplayData]) {
        self.cards = cards
    }
}
