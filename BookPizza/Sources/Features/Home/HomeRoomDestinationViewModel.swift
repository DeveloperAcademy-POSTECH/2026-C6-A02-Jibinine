//
//  HomeRoomDestinationViewModel.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

import Foundation
import Observation

/// 홈에서 선택한 방 상세의 최초 로딩과 실패 후 재시도, 새로고침을 관리한다.
@MainActor
@Observable
final class HomeRoomDestinationViewModel {
    enum LoadState {
        case idle, loading, loaded, failed
    }

    private(set) var loadState: LoadState = .idle
    private(set) var detailViewModel: RoomDetailViewModel?
    /// 새로고침 실패 안내 (이미 보이는 상세는 그대로 둔다)
    var showsRefreshError = false
    let roomId: String
    private let loader: RoomDetailLoader
    /// 진행 중인 새로고침. 당겨서 새로고침과 자동 갱신이 겹쳐도 요청은 한 번만 나간다
    @ObservationIgnored private var inFlightRefresh: (
        id: UUID, task: Task<RoomDetailDisplayData, Error>, progress: RoomStore.ReadingProgress?
    )?
    @ObservationIgnored private weak var roomStore: RoomStore?
    @ObservationIgnored private var appliedReadingProgressID: UUID?
    @ObservationIgnored private var latestRefreshID: UUID?

    init(roomId: String, loader: RoomDetailLoader) {
        self.roomId = roomId
        self.loader = loader
    }

    func connect(to roomStore: RoomStore?) {
        self.roomStore = roomStore
    }

    /// 상세 전체를 교체하지 않고 서버 저장이 끝난 내 진도만 즉시 반영한다.
    func applySavedReadingProgress() {
        guard let detailViewModel, let progress = roomStore?.readingProgress(for: roomId),
              progress.id != appliedReadingProgressID else { return }
        detailViewModel.updateDetail(progress.applying(to: detailViewModel.detail))
        appliedReadingProgressID = progress.id
    }

    func loadIfNeeded() async -> RoomDetailDisplayData? {
        guard loadState == .idle else { return nil }
        return await load()
    }

    func retry() async -> RoomDetailDisplayData? {
        guard loadState == .failed else { return nil }
        return await load()
    }

    /// 이미 보이는 상세를 최신 정보로 바꾼다 (당겨서 새로고침, 자동 갱신)
    /// - 상세 뷰모델을 새로 만들지 않고 내용만 교체해서 스크롤 위치·열린 화면이 유지된다
    /// - showsError: 사용자가 직접 당긴 경우만 실패를 알린다 (알림으로 인한 자동 갱신은 조용히 넘어감)
    /// - Returns: 새로 받은 상세 (호출한 쪽이 공용 저장소에 반영). 실패하면 nil
    func refresh(showsError: Bool = true) async -> RoomDetailDisplayData? {
        guard loadState == .loaded, let detailViewModel else { return nil }

        // 공유 요청의 모든 대기자가 같은 시작 시점으로 최신 저장 진도를 보정한다.
        if inFlightRefresh == nil {
            let loader = loader
            let roomId = roomId
            let progress = roomStore?.readingProgress(for: roomId)
            let task = Task { try await loader.loadDetail(roomId: roomId) }
            let id = UUID()
            latestRefreshID = id
            inFlightRefresh = (id, task, progress)
        }
        guard let request = inFlightRefresh else { return nil }
        defer { if inFlightRefresh?.id == request.id { inFlightRefresh = nil } }

        do {
            let loaded = try await request.task.value
            // 앞 요청의 늦은 대기자가 더 최근 요청의 결과를 다시 덮지 않게 한다.
            guard latestRefreshID == request.id else { return detailViewModel.detail }
            let detail = roomStore?.preservingReadingProgress(in: loaded, since: request.progress) ?? loaded
            detailViewModel.updateDetail(detail) // 뷰모델을 새로 만드는게 아니라 같은 객체에 detail만 넣으면 @Observable이 바뀐 부분만 다시 그림.
            appliedReadingProgressID = roomStore?.readingProgress(for: roomId)?.id
            return detail
        } catch {
            if showsError, latestRefreshID == request.id { showsRefreshError = true }
            return nil
        }
    }

    /// 다른 곳(공용 저장소)에서 이미 받아 온 최신 상세로 바꾼다. 서버에 다시 요청하지 않는다
    /// - 처음 불러오는 중이면 무시한다 (곧 끝날 처음 조회가 최신 정보를 가져온다)
    func apply(_ detail: RoomDetailDisplayData) {
        guard loadState == .loaded, detail.id == roomId else { return }
        detailViewModel?.updateDetail(detail)
    }

    /// 상세가 보이는 동안 참여자를 구독해 다른 멤버의 진도·완독·나가기를 바로 반영한다
    /// - 부른 쪽의 task가 취소되면(화면을 떠남) 스트림이 끝나면서 Firestore 구독도 해제된다
    /// - onChange: 바뀐 상세 (호출한 쪽이 공용 저장소에 반영). 바뀐 게 없으면 부르지 않는다
    func observeParticipants(onChange: (RoomDetailDisplayData) -> Void) async {
        do {
            for try await participants in loader.roomService.observeParticipants(roomId: roomId) {
                guard let detailViewModel else { continue }
                let changed = detailViewModel.applyParticipants(participants)
                PerformanceSignpost.loadingEvent("RoomParticipantsSnapshot", detail: "room=\(roomId) members=\(participants.count) changed=\(changed)")
                if changed { onChange(detailViewModel.detail) }
            }
        } catch {
            // 구독이 끊겨도 보이는 상세는 그대로 둔다 (당겨서 새로고침으로 최신화 가능, 다시 보일 때 재구독)
        }
    }

    private func load() async -> RoomDetailDisplayData? {
        loadState = .loading
        let progressAtStart = roomStore?.readingProgress(for: roomId)
        do {
            let loaded = try await loader.loadDetail(roomId: roomId)
            try Task.checkCancellation()
            let detail = roomStore?.preservingReadingProgress(in: loaded, since: progressAtStart) ?? loaded
            detailViewModel = RoomDetailViewModel(detail: detail)
            appliedReadingProgressID = roomStore?.readingProgress(for: roomId)?.id
            loadState = .loaded
            return detail
        } catch {
            loadState = Task.isCancelled ? .idle : .failed
            return nil
        }
    }
}
