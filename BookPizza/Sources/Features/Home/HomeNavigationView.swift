//
//  HomeNavigationView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

import Accessibility
import SwiftUI

/// 홈 → 방 상세와 방 만들기 흐름을 조합한다. 다른 담당 화면은 콜백으로 연결한다.
struct HomeNavigationView: View {
    @State private var viewModel: HomeViewModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverEnabled
    @Environment(\.voiceOverLocalization) private var voiceOver
    /// 앱 단위 알림함 (MainTabView가 환경값으로 내려줌. 프리뷰에서는 nil)
    @Environment(NotificationInbox.self) private var notificationInbox: NotificationInbox?
    /// 공용 방 저장소 (MainTabView가 환경값으로 내려줌. 교환독서 탭과 같은 객체, 프리뷰에서는 nil)
    @Environment(RoomStore.self) private var roomStore: RoomStore?
    @State private var path: [Route] = []
    @State private var showsCreation = false
    @State private var createdRoomIdToOpen: String?
    @State private var refreshRequestID: UUID?
    @State private var showsRefreshError = false
    /// 바뀔 때마다 내 방 전체를 다시 불러옴 (처음 한 번 + 다시 시도할 때. 진도 변화는 읽은 방만 갱신)
    @State private var reloadRequestID = UUID()
    /// 이미 처리한 요청. 탭을 다시 열어 task가 재실행돼도 같은 요청이면 다시 불러오지 않는다
    @State private var loadedReloadRequestID: UUID?
    @State private var importedRefreshRequestID: UUID?
    /// 독서 진입 시 상세를 미리 초기화한다. 조회는 독서가 끝나 돌아올 때 시작한다.
    @State private var detailRefreshID = UUID()
    @State private var services: AppServices
    /// 초대코드 입력 다이얼로그 표시 여부
    @State private var showsJoinWithCode = false

    private let currentUser: AppUser?
    private let userId: String
    private let isActive: Bool
    private let coverAssetNameForRoom: (String) -> String?
    private let coverAssetNameForBook: (String) -> String?

    private enum Route: Hashable {
        case detail(roomId: String)
        /// 대화의 장 전체보기 (RoomDiscussionListView)
        case discussions(roomId: String)
        /// 책 읽기 (ReadingDestinationView). discussion이 있으면 그 대화의 쪽을 펼치고 대화를 연다
        case reading(roomId: String, discussion: ReadingDiscussionTarget? = nil)

        var isReading: Bool { readingRoomId != nil }

        /// 책 읽기 화면이면 그 방 ID
        var readingRoomId: String? {
            if case let .reading(roomId, _) = self { return roomId }
            return nil
        }
    }

    init(
        viewModel: HomeViewModel,
        userId: String,
        currentUser: AppUser? = nil,
        services: AppServices,
        isActive: Bool = true,
        coverAssetNameForRoom: @escaping (String) -> String? = { _ in nil },
        coverAssetNameForBook: @escaping (String) -> String? = { _ in nil }
    ) {
        _viewModel = State(initialValue: viewModel)
        self.currentUser = currentUser
        self.userId = userId
        self.isActive = isActive
        // 부모 탭이 다시 그려져도 생성·설정에 사용한 같은 Mock actor들을 유지한다.
        _services = State(initialValue: services)
        self.coverAssetNameForRoom = coverAssetNameForRoom
        self.coverAssetNameForBook = coverAssetNameForBook
    }

    private var loader: RoomDetailLoader {
        RoomDetailLoader(
            userId: userId, roomService: services.room, bookService: services.book,
            userService: services.user, reviewService: services.review
        )
    }

    /// 프리뷰용 Mock (앱에서는 MainTabView가 로그인 사용자·실제 Service를 주입한다)
    init() {
        let mock = AppServices.makeMock(isSignedIn: true)
        let services = AppServices(
            auth: mock.auth, book: mock.book, bookDocument: mock.bookDocument, user: mock.user,
            room: MockRoomService(rooms: [], participants: []), review: mock.review
        )
        self.init(
            viewModel: HomeViewModel(), userId: AppUser.mock.id, services: services,
            coverAssetNameForBook: { Book.mockCoverAssetNames[$0] }
        )
    }

    var body: some View {
        NavigationStack(path: $path) {
            HomeView(
                viewModel: viewModel,
                currentUser: currentUser,
                isActive: isActive && path.isEmpty && !showsCreation && !showsJoinWithCode,
                coverAssetNameForBook: coverAssetNameForBook,
                coverAssetNameForRoom: { roomId in
                    coverAssetNameForRoom(roomId) ?? viewModel.bookId(forRoom: roomId).flatMap(coverAssetNameForBook)
                },
                onReadBook: { openReading(roomId: $0) },
                onOpenRoom: { path.append(.detail(roomId: $0)) },
                onCreateRoom: { showsCreation = true },
                onJoinWithCode: { showsJoinWithCode = true },
                onRefresh: refreshRooms,
                onRetryLoading: { reloadRequestID = UUID() }
            )
            .onAppear {
                PerformanceSignpost.loadingEvent("HomeRootAppeared", detail: "state=\(viewModel.loadState.phase) rooms=\(viewModel.rooms.count)")
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case let .detail(roomId):
                    HomeRoomDestinationView(
                        roomId: roomId,
                        loader: loader,
                        coverAssetNameForBook: coverAssetNameForBook,
                        onDetailLoaded: { viewModel.applyDetail($0) },
                        onReadBook: { openReading(roomId: $0) },
                        onOpenAllDiscussions: { path.append(.discussions(roomId: $0)) },
                        onOpenDiscussion: { openDiscussion(roomId: roomId, discussionId: $0, page: $1) },
                        onRoomNameChanged: { viewModel.updateRoomName(roomId: $0, name: $1) },
                        onCharacterChanged: { viewModel.updateCharacter(roomId: $0, userId: $1, character: $2) },
                        onRoomLeft: handleRoomLeft,
                        isReadingPresented: path.last?.isReading == true
                    )
                    .id("\(roomId)#\(detailRefreshID)")
                case let .discussions(roomId):
                    RoomDiscussionListView(roomId: roomId, loader: loader) {
                        openDiscussion(roomId: roomId, discussionId: $0, page: $1)
                    }
                case let .reading(roomId, discussion):
                    ReadingDestinationView(
                        roomId: roomId, userId: userId, services: services, openingDiscussion: discussion,
                        onReadingCompleted: { finishReading(roomId: roomId) }
                    )
                }
            }
        }
        // iPad 알림 버튼 (탭 바 줄 오른쪽 끝). 홈 첫 화면일 때만
        // - 투명한 내비게이션 바에 덮이지 않게 NavigationStack 바깥에 겹쳐 그린다
        .notificationBellOverlay(isVisible: path.isEmpty)
        // 홈의 알림 버튼(iPhone 헤더·iPad 겹쳐 그린 버튼)은 교환독서 탭으로 옮기지 않고 홈 안에서 연다 (MainTabView 기본 이동을 덮어씀)
        .environment(\.openNotification, OpenNotificationAction { target in
            openNotificationDestination(target)
        })
        .toolbar(path.isEmpty ? .visible : .hidden, for: .tabBar)
        // 책 읽기에서 돌아오면 진도가 바뀌었으니 읽은 방만 다시 불러온다 (전체 목록은 다시 부르지 않음)
        .onChange(of: path, initial: true) { oldPath, newPath in
            guard let roomId = oldPath.last?.readingRoomId, newPath.last?.isReading != true else { return }
            // 상세로 돌아왔으면 상세가 다시 불러오면서 onDetailLoaded로 저장소도 갱신된다. 아니면 저장소에서 그 방만 갱신
            guard newPath.last != .detail(roomId: roomId) else { return }
            Task { try? await roomStore?.reloadRoom(roomId) }
        }
        .fullScreenCover(isPresented: $showsCreation, onDismiss: finishCreationPresentation) {
            RoomCreationFlowView(
                userID: userId,
                services: services,
                onDismiss: { showsCreation = false },
                onEnterRoom: { room in
                    createdRoomIdToOpen = room.id
                    showsCreation = false
                }
            )
            .environment(\.services, services)
        }
        // 초대코드 입력 → 토핑 선택 → 입장. 모달이 닫힌 뒤 방 상세로 이동 (방 만들기와 같은 흐름)
        .joinRoomWithCode(
            isPresented: $showsJoinWithCode,
            userID: userId,
            services: services,
            onEnterRoom: { room in
                path.append(.detail(roomId: room.id))
            }
        )
        .environment(\.services, services)
        // 저장소가 생기거나(로그인) 바뀌면(계정 전환) 뷰모델에 연결한다
        .onChange(of: roomStore.map { ObjectIdentifier($0) }, initial: true) {
            connectRoomStore()
        }
        // 처음 한 번, 그리고 reloadRequestID가 바뀌었을 때만 내 방 전체를 다시 불러온다
        // (.task는 탭이 다시 보일 때도 재실행되므로 이미 처리한 요청이면 건너뛴다)
        .task(id: reloadRequestID) {
            guard loadedReloadRequestID != reloadRequestID else {
                PerformanceSignpost.loadingEvent("HomeReloadSkipped", detail: "request=\(reloadRequestID.uuidString)")
                return
            }
            await loadRooms(requestID: reloadRequestID)
        }
        .onChange(of: viewModel.loadState.hasLoadedContent) { _, loaded in
            if loaded {
                PerformanceSignpost.loadingEvent("HomeInitialLoadingEnded", detail: "rooms=\(viewModel.rooms.count)")
            }
        }
        // 알림 구독은 MainTabView가 앱 단위로 한다. 홈 첫 화면에서는 새 알림 도착을 VoiceOver로 알려 준다
        .onChange(of: notificationInbox?.latestUnreadArrivalIDs ?? []) { _, ids in
            announceNewNotifications(ids)
        }
        .task(id: refreshRequestID) {
            guard let requestID = refreshRequestID, importedRefreshRequestID != requestID else { return }
            connectRoomStore()
            do {
                try await PerformanceSignpost.$loadingContext.withValue("home-import request=\(requestID.uuidString)") {
                    try await viewModel.importNewRooms(using: loader)
                }
                importedRefreshRequestID = requestID
            } catch {
                if !Task.isCancelled { showsRefreshError = true }
            }
        }
        .alert("방 목록을 갱신하지 못했어요.", isPresented: $showsRefreshError) {
            Button("다시 시도") { reloadRequestID = UUID() }
            Button("확인", role: .cancel) {}
        } message: {
            Text("잠시 후 다시 시도해 주세요.")
        }
    }

    private func announceNewNotifications(_ ids: Set<String>) {
        guard !ids.isEmpty, isVoiceOverEnabled, scenePhase == .active, isActive,
              path.isEmpty, !showsCreation, !showsJoinWithCode,
              let notificationInbox, notificationInbox.userId == userId else { return }

        let arrivals = notificationInbox.notifications.filter { ids.contains($0.id) && !$0.isRead }
        guard let first = arrivals.first else { return }

        let message = arrivals.count == 1
            ? first.accessibilityArrival(using: voiceOver)
            : voiceOver("home.notifications.arrived", "새 알림 \(arrivals.count)개가 도착했어요.")
        // 사용자가 탐색 중인 요소의 낭독을 끊지 않도록 안내를 대기열에 넣는다.
        var announcement = AttributedString(message)
        announcement.accessibilitySpeechAnnouncementPriority = .low
        AccessibilityNotification.Announcement(announcement).post()
    }

    /// 홈에서 바로 읽었어도 완독 후에는 해당 방 상세로 이동한다. 기존 상세는 중복해서 쌓지 않는다.
    private func finishReading(roomId: String) {
        guard path.last?.readingRoomId == roomId else { return }
        path.removeLast()
        if let detailIndex = path.lastIndex(of: .detail(roomId: roomId)) {
            path = Array(path.prefix(through: detailIndex))
        } else {
            path.append(.detail(roomId: roomId))
        }
    }

    /// 알림의 갈 곳을 홈 안에서 연다 (입장 알림: 방 상세 / 대화 알림: 읽기 화면에서 대화)
    private func openNotificationDestination(_ target: HomeNotificationDestination) {
        switch target {
        case let .room(roomId):
            path.append(.detail(roomId: roomId))
        case let .discussion(roomId, discussionId, page):
            openDiscussion(roomId: roomId, discussionId: discussionId, page: page)
        }
    }

    /// 대화 카드 → 읽기 화면에서 그 대화의 쪽을 펼치고 대화를 연다
    private func openDiscussion(roomId: String, discussionId: String, page: Int) {
        openReading(roomId: roomId, discussion: ReadingDiscussionTarget(discussionID: discussionId, page: page))
    }

    private func openReading(roomId: String, discussion: ReadingDiscussionTarget? = nil) {
        // 화면을 닫은 뒤 초기화하면 이전 상세가 먼저 노출되므로, 읽기 화면 아래에서 미리 준비한다.
        detailRefreshID = UUID()
        path.append(.reading(roomId: roomId, discussion: discussion))
    }

    /// - forceReload: 당겨서 새로고침처럼 무조건 전체를 다시 불러올 때 true
    /// - 처음 요청(loadedReloadRequestID == nil)이면 저장소에 이미 있는 목록을 그대로 쓴다 (교환독서 탭이 먼저 불러왔으면 조회 생략)
    private func loadRooms(requestID: UUID, forceReload: Bool = false) async {
        connectRoomStore()
        let reload = forceReload || loadedReloadRequestID != nil
        do {
            try await PerformanceSignpost.$loadingContext.withValue("home request=\(requestID.uuidString) reload=\(reload) hasSuccessfulLoad=\(viewModel.loadState.hasLoadedContent)") {
                try await PerformanceSignpost.measureLoading("HomeRoomsReload") {
                    try await viewModel.loadRooms(using: loader, reload: reload)
                }
            }
            loadedReloadRequestID = requestID
        } catch is CancellationError {
            // 중간에 탭을 떠나 취소되면 처리하지 않은 요청으로 남겨, 다시 보일 때 이어서 불러온다
            #if DEBUG
            print("[Home] 방 목록 로딩 취소됨")
            #endif
            return
        } catch {
            if Task.isCancelled { return }
            // 첫 실패는 본문의 재시도로, 재갱신 실패는 기존 화면 위의 안내로 처리한다.
            if viewModel.loadState.hasLoadedContent { showsRefreshError = true }
        }
    }

    /// 당겨서 새로고침: 끝날 때까지 기다려야 스피너가 로딩이 끝난 뒤 사라진다.
    /// reloadRequestID를 바꾸면 .task가 따로 실행되어 바로 끝나므로 직접 불러온다.
    private func refreshRooms() async {
        await loadRooms(requestID: reloadRequestID, forceReload: true)
    }

    /// 환경값으로 받은 공용 저장소를 뷰모델에 연결한다 (이미 같은 저장소면 아무것도 안 함)
    private func connectRoomStore() {
        if let roomStore { viewModel.connect(roomStore) }
    }

    private func finishCreationPresentation() {
        // 모달이 완전히 닫힌 뒤 상세로 이동해 두 화면의 전환이 겹치지 않게 한다.
        if let roomId = createdRoomIdToOpen {
            createdRoomIdToOpen = nil
            path.append(.detail(roomId: roomId))
        } else {
            refreshRequestID = UUID()
        }
    }

    private func handleRoomLeft(_ roomId: String) {
        viewModel.removeRoom(id: roomId)
        if path.last == .detail(roomId: roomId) {
            path.removeAll()
        }
    }
}
