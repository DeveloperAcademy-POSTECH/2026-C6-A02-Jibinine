//
//  HomeNavigationView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

import SwiftUI

/// 홈 → 방 상세와 방 만들기 흐름을 조합한다. 다른 담당 화면은 콜백으로 연결한다.
struct HomeNavigationView: View {
    @State private var viewModel: HomeViewModel
    @State private var path: [Route] = []
    @State private var showsCreation = false
    @State private var createdRoomIdToOpen: String?
    @State private var refreshRequestID: UUID?
    @State private var showsRefreshError = false
    /// 처음 방 목록을 다 불러오기 전에는 빈 상태 대신 로딩을 보여준다
    @State private var hasLoadedRooms = false
    /// 바뀔 때마다 내 방 전체를 다시 불러옴 (처음 한 번 + 진도 변화 등 요청이 있을 때)
    @State private var reloadRequestID = UUID()
    /// 이미 처리한 요청. 탭을 다시 열어 task가 재실행돼도 같은 요청이면 다시 불러오지 않는다
    @State private var loadedReloadRequestID: UUID?
    @State private var importedRefreshRequestID: UUID?
    /// 책 읽기에서 돌아오면 바꿔서 방 상세를 새로 불러옴 (진도 반영)
    @State private var detailRefreshID = UUID()
    @State private var services: AppServices
    /// 초대코드 입력 다이얼로그 표시 여부
    @State private var showsJoinWithCode = false

    private let userId: String
    private let notificationService: (any HomeNotificationService)?
    private let coverAssetNameForRoom: (String) -> String?
    private let coverAssetNameForBook: (String) -> String?

    private enum Route: Hashable {
        case detail(roomId: String)
        /// 대화의 장 전체보기 (RoomDiscussionListView)
        case discussions(roomId: String)
        /// 책 읽기 (ReadingDestinationView). discussion이 있으면 그 대화의 쪽을 펼치고 대화를 연다
        case reading(roomId: String, discussion: ReadingDiscussionTarget? = nil)

        var isReading: Bool {
            if case .reading = self { return true }
            return false
        }
    }

    init(
        viewModel: HomeViewModel,
        userId: String,
        services: AppServices,
        notificationService: @MainActor () -> (any HomeNotificationService)? = { FirestoreHomeNotificationService() },
        coverAssetNameForRoom: @escaping (String) -> String? = { _ in nil },
        coverAssetNameForBook: @escaping (String) -> String? = { _ in nil }
    ) {
        _viewModel = State(initialValue: viewModel)
        self.userId = userId
        self.notificationService = notificationService()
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
            notificationService: { nil },
            coverAssetNameForBook: { Book.mockCoverAssetNames[$0] }
        )
    }

    var body: some View {
        NavigationStack(path: $path) {
            HomeView(
                viewModel: viewModel,
                coverAssetNameForRoom: { roomId in
                    coverAssetNameForRoom(roomId) ?? viewModel.bookId(forRoom: roomId).flatMap(coverAssetNameForBook)
                },
                onReadBook: { path.append(.reading(roomId: $0)) },
                onOpenRoom: { path.append(.detail(roomId: $0)) },
                onCreateRoom: { showsCreation = true },
                onJoinWithCode: { showsJoinWithCode = true },
                onRefresh: refreshRooms, onOpenNotification: { notification in
                    Task {
                        if let target = await viewModel.openNotification(notification) {
                            switch target {
                            case let .room(roomId):
                                path.append(.detail(roomId: roomId))
                            case let .discussion(roomId, discussionId, page):
                                openDiscussion(roomId: roomId, discussionId: discussionId, page: page)
                            }
                        }
                    }
                }
            )
            .onAppear {
                PerformanceSignpost.loadingEvent("HomeRootAppeared", detail: "loadingEnded=\(hasLoadedRooms) rooms=\(viewModel.rooms.count)")
            }
            .overlay {
                if !hasLoadedRooms {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.surfaceCanvas.ignoresSafeArea())
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case let .detail(roomId):
                    HomeRoomDestinationView(
                        roomId: roomId,
                        loader: loader,
                        coverAssetNameForBook: coverAssetNameForBook,
                        onDetailLoaded: { viewModel.applyDetail($0) },
                        onReadBook: { path.append(.reading(roomId: $0)) },
                        onOpenAllDiscussions: { path.append(.discussions(roomId: $0)) },
                        onOpenDiscussion: { openDiscussion(roomId: roomId, discussionId: $0, page: $1) },
                        onRoomNameChanged: { viewModel.updateRoomName(roomId: $0, name: $1) },
                        onCharacterChanged: { viewModel.updateCharacter(roomId: $0, userId: $1, character: $2) },
                        onRoomLeft: handleRoomLeft
                    )
                    .id("\(roomId)#\(detailRefreshID)")
                case let .discussions(roomId):
                    RoomDiscussionListView(roomId: roomId, loader: loader) {
                        openDiscussion(roomId: roomId, discussionId: $0, page: $1)
                    }
                case let .reading(roomId, discussion):
                    ReadingDestinationView(
                        roomId: roomId, userId: userId, services: services, openingDiscussion: discussion
                    )
                }
            }
        }
        .toolbar(path.isEmpty ? .visible : .hidden, for: .tabBar)
        // 책 읽기에서 돌아오면 진도가 바뀌었으니 상세와 목록을 다시 불러온다
        .onChange(of: path, initial: true) { oldPath, newPath in
            if oldPath.last?.isReading == true, newPath.last?.isReading != true {
                detailRefreshID = UUID()
                reloadRequestID = UUID()
            }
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
        // 처음 한 번, 그리고 reloadRequestID가 바뀌었을 때만 내 방 전체를 다시 불러온다
        // (.task는 탭이 다시 보일 때도 재실행되므로 이미 처리한 요청이면 건너뛴다)
        .task(id: reloadRequestID) {
            guard loadedReloadRequestID != reloadRequestID else {
                PerformanceSignpost.loadingEvent("HomeReloadSkipped", detail: "request=\(reloadRequestID.uuidString)")
                return
            }
            await loadRooms(requestID: reloadRequestID)
        }
        .onChange(of: hasLoadedRooms) { _, loaded in
            if loaded {
                PerformanceSignpost.loadingEvent("HomeInitialLoadingEnded", detail: "rooms=\(viewModel.rooms.count)")
            }
        }
        .task(id: userId) {
            if let notificationService {
                await viewModel.observeNotifications(userId: userId, service: notificationService)
            }
        }
        .alert("알림", isPresented: Binding(
            get: { viewModel.notificationErrorMessage != nil },
            set: { if !$0 { viewModel.notificationErrorMessage = nil } }
        )) {
            Button("확인", role: .cancel) { viewModel.notificationErrorMessage = nil }
        } message: {
            Text(viewModel.notificationErrorMessage ?? "")
        }
        .task(id: refreshRequestID) {
            guard let requestID = refreshRequestID, importedRefreshRequestID != requestID else { return }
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
            Button("다시 시도") { refreshRequestID = UUID() }
            Button("확인", role: .cancel) {}
        } message: {
            Text("잠시 후 다시 시도해 주세요.")
        }
    }

    /// 대화 카드 → 읽기 화면에서 그 대화의 쪽을 펼치고 대화를 연다
    private func openDiscussion(roomId: String, discussionId: String, page: Int) {
        path.append(.reading(roomId: roomId, discussion: ReadingDiscussionTarget(discussionID: discussionId, page: page)))
    }

    private func loadRooms(requestID: UUID) async {
        do {
            try await PerformanceSignpost.$loadingContext.withValue("home request=\(requestID.uuidString) hasSuccessfulLoad=\(loadedReloadRequestID != nil)") {
                try await PerformanceSignpost.measureLoading("HomeRoomsReload") {
                    try await viewModel.reloadRooms(using: loader)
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
            showsRefreshError = true
        }
        hasLoadedRooms = true
    }

    /// 당겨서 새로고침: 끝날 때까지 기다려야 스피너가 로딩이 끝난 뒤 사라진다.
    /// reloadRequestID를 바꾸면 .task가 따로 실행되어 바로 끝나므로 직접 불러온다.
    private func refreshRooms() async {
        await loadRooms(requestID: reloadRequestID)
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
