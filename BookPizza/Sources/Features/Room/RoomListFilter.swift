//
//  RoomListFilter.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/12/26.
//

/// 방 목록에서 사용하는 상태 필터. 참여 인원과 관계없이 읽는 방은 진행 중으로 표시한다.
nonisolated enum RoomListFilter: String, CaseIterable, Identifiable {
    case all
    case reading
    case finished

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "전체"
        case .reading: "진행 중"
        case .finished: "완독"
        }
    }

    var emptyTitle: String {
        switch self {
        case .all: "표시할 교환독서 방이 없어요."
        case .reading: "진행 중인 교환독서 방이 없어요."
        case .finished: "완독한 교환독서 방이 없어요."
        }
    }

    func includes(_ status: RoomStatus) -> Bool {
        switch self {
        case .all: status == .reading || status == .finished
        case .reading: status == .reading
        case .finished: status == .finished
        }
    }
}
