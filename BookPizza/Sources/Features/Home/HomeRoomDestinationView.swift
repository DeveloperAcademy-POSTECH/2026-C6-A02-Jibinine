//
//  HomeRoomDestinationView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

import SwiftUI

/// 방 ID의 표시 정보를 준비한 뒤 기존 RoomDetailView를 재사용한다.
struct HomeRoomDestinationView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: HomeRoomDestinationViewModel
    /// 앱 단위 알림함 (방에 들어오면 이 방 알림을 읽음 처리)
    @Environment(NotificationInbox.self) private var notificationInbox: NotificationInbox?
    /// 공용 방 저장소 (입장 알림으로 저장소가 이 방을 다시 받으면 그 값을 그대로 쓴다. 프리뷰에서는 nil)
    @Environment(RoomStore.self) private var roomStore: RoomStore?
    /// 지금 화면에 보이는지 (책 읽기·대화 전체보기를 위에 띄우면 false)
    @State private var isVisible = false
    /// 독서 중에는 상세를 그대로 보관하고, 돌아오면 화면을 유지한 채 갱신한다.
    let isReadingPresented: Bool
    let coverAssetNameForBook: (String) -> String?
    let onDetailLoaded: (RoomDetailDisplayData) -> Void
    let onReadBook: (String) -> Void
    let onOpenAllDiscussions: (String) -> Void
    let onOpenDiscussion: (String, Int) -> Void
    let onRoomNameChanged: (String, String) -> Void
    let onCharacterChanged: (String, String, RoomCardCharacter) -> Void
    let onRoomLeft: (String) -> Void
    /// 불러오기 화면의 돌아가기 버튼 문구 (교환독서 탭에서는 "목록으로 돌아가기")
    let backDestination: BackDestination
    /// 분할 화면의 상세는 스택 루트이므로 dismiss 대신 선택을 해제한다.
    let onBack: (() -> Void)?

    init(
        roomId: String,
        loader: RoomDetailLoader,
        coverAssetNameForBook: @escaping (String) -> String?,
        onDetailLoaded: @escaping (RoomDetailDisplayData) -> Void,
        onReadBook: @escaping (String) -> Void,
        onOpenAllDiscussions: @escaping (String) -> Void,
        onOpenDiscussion: @escaping (String, Int) -> Void,
        onRoomNameChanged: @escaping (String, String) -> Void,
        onCharacterChanged: @escaping (String, String, RoomCardCharacter) -> Void,
        onRoomLeft: @escaping (String) -> Void,
        backDestination: BackDestination = .home,
        onBack: (() -> Void)? = nil,
        isReadingPresented: Bool = false
    ) {
        _viewModel = State(initialValue: HomeRoomDestinationViewModel(roomId: roomId, loader: loader))
        self.isReadingPresented = isReadingPresented
        self.coverAssetNameForBook = coverAssetNameForBook
        self.onDetailLoaded = onDetailLoaded
        self.onReadBook = onReadBook
        self.onOpenAllDiscussions = onOpenAllDiscussions
        self.onOpenDiscussion = onOpenDiscussion
        self.onRoomNameChanged = onRoomNameChanged
        self.onCharacterChanged = onCharacterChanged
        self.onRoomLeft = onRoomLeft
        self.backDestination = backDestination
        self.onBack = onBack
    }

    var body: some View {
        Group {
            if let detailViewModel = viewModel.detailViewModel {
                RoomDetailView(
                    viewModel: detailViewModel,
                    coverAssetName: coverAssetNameForBook(detailViewModel.detail.bookId),
                    onReadBook: onReadBook,
                    onOpenAllDiscussions: onOpenAllDiscussions,
                    onOpenDiscussion: onOpenDiscussion,
                    onRoomNameChanged: onRoomNameChanged,
                    onCharacterChanged: onCharacterChanged,
                    onRoomLeft: onRoomLeft,
                    onRefresh: { await refresh() }
                )
            } else {
                loadingContent
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .task(id: isReadingPresented) {
            viewModel.connect(to: roomStore)
            guard !isReadingPresented else { return }
            let alreadyLoaded = viewModel.loadState == .loaded
            if alreadyLoaded {
                viewModel.applySavedReadingProgress()
                PerformanceSignpost.loadingEvent("RoomDetailReused", detail: "room=\(viewModel.roomId)")
            }
            if let detail = await viewModel.loadIfNeeded() { onDetailLoaded(detail) }
            // 이미 보던 상세는 로딩 화면으로 바꾸지 않는다. 새 대화·리뷰는 뒤에서 한 번 갱신한다.
            if alreadyLoaded { await refresh(showsError: false) }
        }
        // 방에 들어오면 이 방 알림을 읽음 처리 → 방 카드의 종이 꺼진다
        // 안 읽은 개수를 id로 둬서, 방 상세를 보고 있는 동안 새 알림이 와도 바로 다시 읽음 처리한다
        .task(id: notificationInbox?.unreadCount(inRoom: viewModel.roomId)) {
            guard let notificationInbox, notificationInbox.unreadCount(inRoom: viewModel.roomId) > 0 else { return }
            // 실패해도 다음에 방에 들어올 때 다시 시도되므로 따로 알리지 않는다
            try? await notificationInbox.markRoomAsRead(viewModel.roomId)
        }
        // 상세를 보는 중 이 방에 새 대화의 장·댓글 알림이 오면 상세를 다시 불러온다
        // .task(id:)가 아니라 onChange + Task: 알림이 연달아 와도 이전 갱신이 취소되지 않게 (겹치면 refresh()가 한 번으로 합침)
        .onChange(of: notificationInbox?.latestDiscussionActivityEvent) { _, event in
            guard let event, event.roomIDs.contains(viewModel.roomId) else { return } // 이 방만 알람 처리
            refreshForNewActivity()
        }
        // 새 입장 알림: 목록에 있는 방이면 MainTabView가 저장소에서 이 방을 다시 불러온다 → 아래 onChange로 받는다
        // 저장소에 없는 방(목록을 불러오기 전에 열린 방 등)일 때만 상세가 직접 불러온다
        .onChange(of: notificationInbox?.latestRoomJoinedEvent) { _, event in
            guard let event, event.roomIDs.contains(viewModel.roomId),
                  roomStore?.detail(for: viewModel.roomId) == nil else { return }
            refreshForNewActivity()
        }
        // 저장소가 이 방을 서버에서 다시 받았으면 같은 정보로 맞춘다 (추가 요청 없음, 안 보일 때도 반영)
        .onChange(of: roomStore?.latestReloadedRoom) { _, event in
            guard let event, event.roomId == viewModel.roomId,
                  let detail = roomStore?.detail(for: event.roomId) else { return }
            viewModel.apply(detail)
        }
        .onChange(of: roomStore?.latestReadingProgress) { _, progress in
            guard progress?.participant.roomId == viewModel.roomId else { return }
            viewModel.connect(to: roomStore)
            viewModel.applySavedReadingProgress()
        }
        // 상세가 보이는 동안만 참여자 구독 (진도·완독·나가기 실시간 반영)
        // id가 false가 되면(다른 화면을 위에 띄움, 화면을 떠남) task가 취소되면서 구독도 해제된다 → 안 보일 땐 읽기 비용 없음
        .task(id: viewModel.loadState == .loaded && isVisible && !isReadingPresented) {
            guard viewModel.loadState == .loaded, isVisible, !isReadingPresented else { return }
            await viewModel.observeParticipants { onDetailLoaded($0) }
        }
        .onAppear {
            isVisible = true
        }
        .onDisappear { isVisible = false }
        .alert("방 정보를 새로고침하지 못했어요.", isPresented: $viewModel.showsRefreshError) {
            Button("확인", role: .cancel) {}
        } message: {
            Text("잠시 후 다시 시도해 주세요.")
        }
    }

    /// 이 방에 새 활동(알림)이 생겼을 때 상세를 갱신한다
    /// - 상세 위에 대화 전체보기나 방 설정을 띄워 둔 동안에도 상세 뷰는 내비게이션 스택에 살아 있어서 onChange가 계속 불림.
    ///   그때마다 불러오면 댓글이 쏟아질 때 안 보이는 화면을 위해 매번 조회함.
    ///   보이지 않을 때는 생략하고, 복귀 시 위 task에서 최신 정보를 한 번 조회한다.
    private func refreshForNewActivity() {
        guard isVisible, !isReadingPresented else { return }
        Task { await refresh(showsError: false) }
    }

    /// 상세를 다시 불러오고, 홈·교환독서 카드(공용 저장소)에도 반영한다
    /// - showsError: 당겨서 새로고침은 true(실패 안내), 알림으로 인한 자동 갱신은 false
    private func refresh(showsError: Bool = true) async {
        if let detail = await viewModel.refresh(showsError: showsError) { onDetailLoaded(detail) }
    }

    enum BackDestination {
        case home
        case list

        var title: String {
            switch self {
            case .home: String(localized: "홈으로 돌아가기")
            case .list: String(localized: "목록으로 돌아가기")
            }
        }

        func accessibilityTitle(using voiceOver: VoiceOverLocalization) -> String {
            switch self {
            case .home: voiceOver("room.detail.back.home", "홈으로 돌아가기")
            case .list: voiceOver("room.detail.back.list", "목록으로 돌아가기")
            }
        }
    }

    private var loadingContent: some View {
        VStack(spacing: 24) {
            if viewModel.loadState == .failed {
                Text("방 정보를 불러오지 못했어요.")
                    .font(Font.Pretendard.title2)
                    .accessibilityLabel(voiceOver("room.detail.loading.failed", "방 정보를 불러오지 못했어요."))
                Button("다시 시도") {
                    Task {
                        if let detail = await viewModel.retry() { onDetailLoaded(detail) }
                    }
                }
                .buttonStyle(.borderedProminent)
                .accessibilityLabel(voiceOver("room.list.loading.retry", "다시 시도"))
            } else {
                DoughLoadingIndicator(size: .large)
                    // 아래 문구가 무엇을 기다리는지 알려주므로, "진행 중"을 따로 읽지 않는다
                    .accessibilityHidden(true)
                Text("방 정보를 불러오는 중이에요.")
                    .font(Font.Pretendard.body)
                    .accessibilityLabel(voiceOver("room.detail.loading.inProgress", "방 정보를 불러오는 중이에요."))
            }
            Button(backDestination.title) {
                if let onBack { onBack() } else { dismiss() }
            }
            .font(Font.Pretendard.headline)
            .accessibilityLabel(backDestination.accessibilityTitle(using: voiceOver))
        }
        .foregroundStyle(Color.textSecondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.surfaceCanvas.ignoresSafeArea())
        .navigationTitle("")
        // 불러온 뒤의 방 상세와 같은 상단 줄 (불러오는 동안 뒤로가기 위치가 바뀌지 않게)
        .navigationHeader()
    }
}
