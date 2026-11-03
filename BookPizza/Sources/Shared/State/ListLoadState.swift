//
//  ListLoadState.swift
//  BookPizza
//
//  Created by JISEOK SONG on 11/3/26.
//

import Foundation

/// 최초 조회와 기존 내용을 유지하는 재갱신을 구분하는 목록 상태.
nonisolated struct ListLoadState {
    nonisolated enum Phase: Equatable {
        case idle
        case loading
        case loaded
        case refreshing
        case failed
    }

    private(set) var phase: Phase
    private var activeRequestID: UUID?

    /// 성공적으로 조회한 빈 배열도 표시할 수 있는 정상 결과다.
    var hasLoadedContent: Bool { phase == .loaded || phase == .refreshing }

    init(hasLoadedContent: Bool = false) {
        phase = hasLoadedContent ? .loaded : .idle
    }

    mutating func begin() -> UUID {
        phase = hasLoadedContent ? .refreshing : .loading
        let id = UUID()
        activeRequestID = id
        return id
    }

    func isCurrent(_ requestID: UUID) -> Bool {
        activeRequestID == requestID
    }

    /// 상세에서 받은 새 방이나 프리뷰 데이터를 조회 중에도 바로 표시한다.
    mutating func markContentAvailable() {
        phase = activeRequestID == nil ? .loaded : .refreshing
    }

    mutating func finish(_ requestID: UUID) {
        guard isCurrent(requestID) else { return }
        activeRequestID = nil
        phase = .loaded
    }

    mutating func fail(_ requestID: UUID, isCancelled: Bool) {
        guard isCurrent(requestID) else { return }
        activeRequestID = nil
        if hasLoadedContent {
            phase = .loaded
        } else {
            phase = isCancelled ? .idle : .failed
        }
    }
}
