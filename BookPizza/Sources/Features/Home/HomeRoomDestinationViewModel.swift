//
//  HomeRoomDestinationViewModel.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

import Foundation
import Observation

/// 홈에서 선택한 방 상세의 최초 로딩과 실패 후 재시도를 관리한다.
@MainActor
@Observable
final class HomeRoomDestinationViewModel {
    enum LoadState {
        case idle, loading, loaded, failed
    }

    private(set) var loadState: LoadState = .idle
    private(set) var detailViewModel: RoomDetailViewModel?
    let roomId: String
    private let loader: RoomDetailLoader

    init(roomId: String, loader: RoomDetailLoader) {
        self.roomId = roomId
        self.loader = loader
    }

    func loadIfNeeded() async -> RoomDetailDisplayData? {
        guard loadState == .idle else { return nil }
        return await load()
    }

    func retry() async -> RoomDetailDisplayData? {
        guard loadState == .failed else { return nil }
        return await load()
    }

    private func load() async -> RoomDetailDisplayData? {
        loadState = .loading
        do {
            let detail = try await loader.loadDetail(roomId: roomId)
            try Task.checkCancellation()
            detailViewModel = RoomDetailViewModel(detail: detail)
            loadState = .loaded
            return detail
        } catch {
            loadState = Task.isCancelled ? .idle : .failed
            return nil
        }
    }
}
