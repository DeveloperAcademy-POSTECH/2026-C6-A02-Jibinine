//
//  RoomNavigationView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/15/26.
//

import SwiftUI

/// 교환독서 탭의 목록 → 상세 이동과 방 만들기·초대코드 참여를 관리한다.
/// - 앱: Service로 내 방 목록·상세를 불러온다 (RoomDetailLoader 공용)
/// - 프리뷰: detailForRoom을 넘기면 주입한 목록·상세를 그대로 쓰고 Service로 다시 불러오지 않는다
/// 다른 탭에서 교환독서 탭에 "이 방의 이 대화를 열어 달라"고 요청할 때 쓰는 값 (알림 버튼)
struct RoomDiscussionRequest: Equatable {
    let roomID: Room.ID
    let target: ReadingDiscussionTarget
}

struct RoomNavigationView: View {
    @State private var listViewModel: RoomListViewModel
    @Environment(\.isDuoDevice) private var isDuoDevice
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.voiceOverLocalization) private var voiceOver
    /// 공용 방 저장소 (MainTabView가 환경값으로 내려줌. 홈 탭과 같은 객체, 프리뷰에서는 nil)
    @Environment(RoomStore.self) private var roomStore: RoomStore?
    @Binding private var requestedRoomID: Room.ID?
    @Binding private var requestedDiscussion: RoomDiscussionRequest?
    @State private var path: [Route] = []
    /// 독서 화면은 분할 내비게이션 밖에 두어 접기·펼치기에도 같은 세션을 유지한다.
    @State private var readingPresentation: ReadingPresentation?
    @State private var readingRoomIDToRefresh: String?
    /// 읽기 모달이 닫힌 뒤 완독한 방 상세를 연다. 뒤로가기로 닫았을 때는 기존 화면을 유지한다.
    @State private var completedReadingRoomID: String?
    /// 초대코드 입력 다이얼로그 표시 여부
    @State private var showsJoinWithCode = false
    /// 방 만들기 전체 화면 표시 여부
    @State private var showsCreation = false
    /// 방 만들기를 마치고 "입장하기"를 누른 방 (모달이 닫힌 뒤 상세로 이동)
    @State private var createdRoomIdToOpen: String?
    /// 바뀔 때마다 목록을 다시 불러옴 (처음 한 번 + 다시 시도·방 만들기를 닫았을 때. 진도 변화는 읽은 방만 갱신)
    @State private var refreshRequestID = UUID()
    /// 이미 처리한 요청. 탭을 다시 열어 task가 재실행돼도 같은 요청이면 다시 불러오지 않는다
    @State private var loadedRequestID: UUID?
    @State private var showsLoadError = false
    /// 독서 진입 시 상세를 미리 초기화한다. 조회는 독서가 끝나 돌아올 때 시작한다.
    @State private var detailRefreshID = UUID()
    /// 부모 탭이 다시 그려져도 같은 Service(Mock actor 포함)를 유지
    @State private var services: AppServices

    private let userId: String
    private let detailForRoom: (@MainActor (String) -> RoomDetailDisplayData?)?
    private let coverAssetNameForBook: (String) -> String?

    private enum Route: Hashable {
        case detail(roomId: String)
        /// 대화의 장 전체보기 (RoomDiscussionListView)
        case discussions(roomId: String)
    }

    private struct ReadingPresentation: Identifiable {
        let id = UUID()
        let roomID: String
        let discussion: ReadingDiscussionTarget?
    }

    init(
        listViewModel: RoomListViewModel,
        userId: String,
        services: AppServices,
        requestedRoomID: Binding<Room.ID?> = .constant(nil),
        requestedDiscussion: Binding<RoomDiscussionRequest?> = .constant(nil),
        detailForRoom: (@MainActor (String) -> RoomDetailDisplayData?)? = nil,
        coverAssetNameForBook: @escaping (String) -> String? = { _ in nil }
    ) {
        _listViewModel = State(initialValue: listViewModel)
        _requestedRoomID = requestedRoomID
        _requestedDiscussion = requestedDiscussion
        self.userId = userId
        _services = State(initialValue: services)
        self.detailForRoom = detailForRoom
        self.coverAssetNameForBook = coverAssetNameForBook
    }

    /// 프리뷰용 Mock (앱에서는 MainTabView가 로그인 사용자·실제 Service를 주입한다)
    init() {
        self.init(listViewModel: RoomListViewModel(), userId: AppUser.mock.id, services: .mock)
    }

    /// 프리뷰처럼 데이터를 직접 주입했으면 Service로 불러오지 않는다
    private var loadsFromService: Bool { detailForRoom == nil }

    private var loader: RoomDetailLoader {
        RoomDetailLoader(
            userId: userId, roomService: services.room, bookService: services.book,
            userService: services.user, reviewService: services.review
        )
    }

    var body: some View {
        navigationLayout
        // iPad 알림 버튼 (탭 바 줄 오른쪽 끝). 목록만 보이는 화면의 첫 화면일 때만 (가로 분할은 방 상세 툴바에)
        // - 투명한 내비게이션 바에 덮이지 않게 NavigationStack 바깥에 겹쳐 그린다
        .notificationBellOverlay(isVisible: !usesSplitLayout && path.isEmpty)
        .toolbar(panePath.wrappedValue.isEmpty ? .visible : .hidden, for: .tabBar)
        .onChange(of: path, initial: true) {
            selectFirstRoomIfNeeded()
        }
        .onChange(of: usesSplitLayout, initial: true) {
            selectFirstRoomIfNeeded()
        }
        .onChange(of: listViewModel.visibleCards.map(\.id), initial: true) {
            selectFirstRoomIfNeeded()
        }
        .fullScreenCover(item: $readingPresentation, onDismiss: finishReadingPresentation) { presentation in
            NavigationStack {
                ReadingDestinationView(
                    roomId: presentation.roomID, userId: userId, services: services,
                    openingDiscussion: presentation.discussion,
                    onReadingCompleted: {
                        completedReadingRoomID = presentation.roomID
                        readingPresentation = nil
                    }
                )
            }
            .environment(\.services, services)
        }
        // 방 만들기 → 토핑 선택 → 초대코드. 모달이 닫힌 뒤 방 상세로 이동 (홈과 같은 흐름)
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
                openRoom(room.id)
            }
        )
        .environment(\.services, services)
        .onChange(of: requestedRoomID, initial: true) { _, roomID in
            openRequestedRoomIfNeeded(roomID)
        }
        .onChange(of: requestedDiscussion, initial: true) { _, request in
            openRequestedDiscussionIfNeeded(request)
        }
        // 저장소가 생기거나(로그인) 바뀌면(계정 전환) 뷰모델에 연결한다
        .onChange(of: roomStore.map { ObjectIdentifier($0) }, initial: true) {
            connectRoomStore()
        }
        // 처음 한 번, 그리고 refreshRequestID가 바뀌었을 때만 목록을 다시 불러온다
        // (.task는 탭이 다시 보일 때도 재실행되므로 이미 처리한 요청이면 건너뛴다)
        // 기존의 .task(id:)는 뷰가 다시 나타날 때마다 처음부터 다시 실행 했었음
        // 그래서 탭을 옮겼다가 돌아오면 id는 그대로인데 loadRooms()가 매번 돌았음
        .task(id: refreshRequestID) {
            guard loadedRequestID != refreshRequestID else {
                PerformanceSignpost.loadingEvent("RoomReloadSkipped", detail: "request=\(refreshRequestID.uuidString)")
                return
            }
            await loadRooms(requestID: refreshRequestID)
        }
        .onChange(of: listViewModel.loadState.hasLoadedContent) { _, loaded in
            if loaded {
                PerformanceSignpost.loadingEvent("RoomInitialLoadingEnded", detail: "rooms=\(listViewModel.cards.count)")
            }
        }
        .alert("방 목록을 갱신하지 못했어요.", isPresented: $showsLoadError) {
            Button("다시 시도") { refreshRequestID = UUID() }
            Button("확인", role: .cancel) {}
        } message: {
            Text("잠시 후 다시 시도해 주세요.")
        }
    }

    private var usesSplitLayout: Bool {
        isDuoDevice && horizontalSizeClass == .regular
    }

    private var selectedRoomID: String? {
        guard usesSplitLayout else { return nil }
        switch path.first {
        case let .detail(roomId), let .discussions(roomId): return roomId
        case nil: return nil
        }
    }

    /// 이동 기록은 접힌 화면 기준으로 보관하고, 펼친 화면의 상세 패널에서만
    /// 첫 방 상세를 루트로 사용한다. 화면 크기가 바뀌어도 기록 자체는 바꾸지 않는다.
    private var panePath: Binding<[Route]> {
        Binding {
            if usesSplitLayout, case .detail = path.first { return Array(path.dropFirst()) }
            return path
        } set: { newPath in
            if let selectedRoomID {
                path = [.detail(roomId: selectedRoomID)] + newPath
            } else {
                path = newPath
            }
        }
    }

    private var navigationLayout: some View {
        GeometryReader { geometry in
            HStack(alignment: .top, spacing: 0) {
                if usesSplitLayout {
                    NavigationStack {
                        // 오른쪽 화면용 안전 여백이 왼쪽 목록 안에도 중복 적용되지 않게 한다.
                        roomList.ignoresSafeArea(.container, edges: .trailing)
                    }
                    .frame(width: geometry.size.width / 3,
                           height: geometry.size.height + geometry.safeAreaInsets.bottom)
                    .clipped()
                    .background(Color.surfaceEmphasized.ignoresSafeArea(.container, edges: .bottom))
                }
                // 방 상세의 이동만 담당한다. 독서는 이 스택 밖의 전체 화면에서 유지한다.
                NavigationStack(path: panePath) {
                    Group {
                        if usesSplitLayout {
                            if let selectedRoomID {
                                detailDestination(roomId: selectedRoomID)
                                    // 가로 분할: 오른쪽 방 상세의 설정 버튼 옆에 알림 버튼 (겹쳐 그리면 설정 버튼을 가림)
                                    .notificationBellInHeader()
                                    .id(selectedRoomID)
                            } else {
                                Color.surfaceCanvas.ignoresSafeArea()
                                    .overlay {
                                        if !listViewModel.loadState.hasLoadedContent {
                                            Color.clear
                                                .frame(width: 112, height: 112)
                                                .allowsHitTesting(false)
                                                .accessibilityElement(children: .ignore)
                                                .accessibilityLabel(voiceOver("room.list.loading.inProgress", "교환독서 정보를 불러오는 중이에요."))
                                        }
                                    }
                            }
                        } else {
                            roomList
                        }
                    }
                    .navigationDestination(for: Route.self, destination: routeDestination)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .leading) {
                    if usesSplitLayout {
                        // 경계 왼쪽에만 그림자를 그려 패널 아래에 가로 띠가 생기지 않게 한다.
                        LinearGradient(colors: [.clear, Color.shadowCard.opacity(0.55)],
                                       startPoint: .leading, endPoint: .trailing)
                            .frame(width: 12)
                            .offset(x: -12)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .zIndex(1)
            }
            .frame(height: geometry.size.height, alignment: .top)
        }
    }

    private var roomList: some View {
        RoomListView(
            viewModel: listViewModel,
            onOpenRoom: openRoom,
            onReadBook: openReading,
            onCreateRoom: { showsCreation = true },
            onJoinWithCode: { showsJoinWithCode = true },
            onRefresh: refreshRooms,
            onRetryLoading: { refreshRequestID = UUID() },
            usesSidebarLayout: usesSplitLayout,
            selectedRoomID: selectedRoomID
        )
        .onAppear {
            PerformanceSignpost.loadingEvent("RoomListRootAppeared", detail: "state=\(listViewModel.loadState.phase) rooms=\(listViewModel.cards.count) service=\(loadsFromService)")
        }
    }

    @ViewBuilder
    private func routeDestination(_ route: Route) -> some View {
        switch route {
        case let .detail(roomId):
            detailDestination(roomId: roomId)
        case let .discussions(roomId):
            RoomDiscussionListView(roomId: roomId, loader: loader) {
                openDiscussion(roomId: roomId, discussionId: $0, page: $1)
            }
        }
    }

    /// 펼친 화면에서는 첫 방을 바로 보여주되, 사용자가 선택한 방과 독서 중인 화면은 유지한다.
    private func selectFirstRoomIfNeeded() {
        guard usesSplitLayout, path.isEmpty, let roomId = listViewModel.visibleCards.first?.id else { return }
        path = [.detail(roomId: roomId)]
    }

    private func openRoom(_ roomId: String) {
        if usesSplitLayout {
            path = [.detail(roomId: roomId)]
        } else {
            path.append(.detail(roomId: roomId))
        }
    }

    @ViewBuilder
    private func detailDestination(roomId: String) -> some View {
        if loadsFromService {
            // 상세는 방 ID로 직접 불러온다 (방금 만들거나 참여한 방도 바로 열림)
            HomeRoomDestinationView(
                roomId: roomId,
                loader: loader,
                coverAssetNameForBook: coverAssetNameForBook,
                onDetailLoaded: { listViewModel.applyDetail($0) },
                onReadBook: openReading,
                onOpenAllDiscussions: { path.append(.discussions(roomId: $0)) },
                onOpenDiscussion: { openDiscussion(roomId: roomId, discussionId: $0, page: $1) },
                onRoomNameChanged: { listViewModel.updateRoomName(roomId: $0, name: $1) },
                onCharacterChanged: { listViewModel.updateCharacter(roomId: $0, userId: $1, character: $2) },
                onRoomLeft: handleRoomLeft,
                backDestination: .list,
                onBack: splitReturnAction,
                isReadingPresented: readingPresentation != nil
            )
            .id("\(roomId)#\(detailRefreshID)")
        } else if let sourceDetail = detailForRoom?(roomId), sourceDetail.id == roomId {
            let detail = listViewModel.applyingSavedChanges(to: sourceDetail)
            RoomDetailView(
                viewModel: RoomDetailViewModel(detail: detail),
                coverAssetName: coverAssetNameForBook(detail.bookId),
                onReadBook: openReading,
                onOpenAllDiscussions: { path.append(.discussions(roomId: $0)) },
                onOpenDiscussion: { openDiscussion(roomId: roomId, discussionId: $0, page: $1) },
                onRoomNameChanged: { roomId, name in
                    listViewModel.updateRoomName(roomId: roomId, name: name)
                },
                onCharacterChanged: { roomId, userId, character in
                    listViewModel.updateCharacter(roomId: roomId, userId: userId, character: character)
                },
                onRoomLeft: handleRoomLeft
            )
        } else {
            ContentUnavailableView {
                Text("방 정보를 찾을 수 없어요.")
                    .font(Font.Pretendard.title2)
            } actions: {
                Button("목록으로 돌아가기") { returnToRoomList() }
                    .font(Font.Pretendard.headline)
            }
            .foregroundStyle(Color.textSecondary)
            .background(Color.surfaceCanvas.ignoresSafeArea())
            .navigationTitle("교환독서")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
        }
    }

    private var splitReturnAction: (() -> Void)? {
        guard usesSplitLayout else { return nil }
        return { returnToRoomList() }
    }

    private func returnToRoomList() {
        path.removeAll()
    }

    private func openReading(_ roomId: String) {
        presentReading(roomId: roomId)
    }

    /// 대화 카드 → 읽기 화면에서 그 대화의 쪽을 펼치고 대화를 연다
    private func openDiscussion(roomId: String, discussionId: String, page: Int) {
        presentReading(roomId: roomId, discussion: ReadingDiscussionTarget(discussionID: discussionId, page: page))
    }

    private func presentReading(roomId: String, discussion: ReadingDiscussionTarget? = nil) {
        guard readingPresentation == nil else { return }
        // 모달이 닫힌 뒤 초기화하면 이전 상세가 먼저 노출되므로, 읽기 화면 아래에서 미리 준비한다.
        detailRefreshID = UUID()
        readingRoomIDToRefresh = roomId
        readingPresentation = ReadingPresentation(roomID: roomId, discussion: discussion)
    }

    private func finishReadingPresentation() {
        guard let roomId = readingRoomIDToRefresh else { return }
        readingRoomIDToRefresh = nil
        if completedReadingRoomID == roomId {
            completedReadingRoomID = nil
            if let detailIndex = path.lastIndex(of: .detail(roomId: roomId)) {
                path = Array(path.prefix(through: detailIndex))
            } else {
                openRoom(roomId)
            }
        }
        // 상세로 돌아오면 상세가 다시 불러오고, 그 외에는 읽은 방만 저장소에서 갱신한다.
        let returnsToDetail = usesSplitLayout
            ? selectedRoomID == roomId && panePath.wrappedValue.isEmpty
            : path.last == .detail(roomId: roomId)
        guard loadsFromService, !returnsToDetail else { return }
        Task { try? await roomStore?.reloadRoom(roomId) }
    }

    /// - forceReload: 당겨서 새로고침처럼 무조건 전체를 다시 불러올 때 true
    /// - 처음 요청(loadedRequestID == nil)이면 저장소에 이미 있는 목록을 그대로 쓴다 (홈 탭이 먼저 불러왔으면 조회 생략)
    private func loadRooms(requestID: UUID, forceReload: Bool = false) async {
        guard loadsFromService else { return }
        connectRoomStore()
        let reload = forceReload || loadedRequestID != nil
        do {
            try await PerformanceSignpost.$loadingContext.withValue("exchange request=\(requestID.uuidString) reload=\(reload) hasSuccessfulLoad=\(listViewModel.loadState.hasLoadedContent)") {
                try await PerformanceSignpost.measureLoading("ExchangeRoomsReload") {
                    try await listViewModel.loadRooms(using: loader, reload: reload)
                }
            }
            loadedRequestID = requestID // 성공했을 때만 처리 완료로 기록
        } catch is CancellationError {
            // 중간에 탭을 떠나 취소되면 처리하지 않은 요청으로 남겨, 다시 보일 때 이어서 불러온다
            #if DEBUG
            print("[Room] 방 목록 로딩 취소됨")
            #endif
            return
        } catch {
            if Task.isCancelled { return }
            if listViewModel.loadState.hasLoadedContent { showsLoadError = true }
        }
    }

    /// 당겨서 새로고침: 끝날 때까지 기다려야 스피너가 로딩이 끝난 뒤 사라진다.
    /// refreshRequestID를 바꾸면 .task가 따로 실행되어 바로 끝나므로 직접 불러온다.
    private func refreshRooms() async {
        await loadRooms(requestID: refreshRequestID, forceReload: true)
    }

    /// 환경값으로 받은 공용 저장소를 뷰모델에 연결한다 (프리뷰처럼 직접 주입한 경우는 연결하지 않음)
    private func connectRoomStore() {
        guard loadsFromService, let roomStore else { return }
        listViewModel.connect(roomStore)
    }

    private func finishCreationPresentation() {
        // 모달이 완전히 닫힌 뒤 상세로 이동해 두 화면의 전환이 겹치지 않게 한다.
        if let roomId = createdRoomIdToOpen {
            createdRoomIdToOpen = nil
            openRoom(roomId)
        } else {
            // 만든 뒤 X로 닫았을 수도 있으니 목록을 다시 불러온다
            refreshRequestID = UUID()
        }
    }

    /// 다른 탭에서 전달된 방을 교환독서 탭의 첫 상세로 연다.
    private func openRequestedRoomIfNeeded(_ roomID: Room.ID?) {
        guard let roomID, !roomID.isEmpty else { return }
        requestedRoomID = nil
        detailRefreshID = UUID()
        // 목록 전체는 다시 부르지 않는다. 상세가 불러오면서 onDetailLoaded로 저장소(목록 카드)도 갱신된다
        path = [.detail(roomId: roomID)]
    }

    /// 다른 탭(알림 버튼)에서 요청한 대화를 연다: 방 상세를 열고, 그 위에 읽기 화면을 띄워 대화를 펼친다
    /// - 읽기 화면을 닫으면 그 방 상세로 돌아온다
    private func openRequestedDiscussionIfNeeded(_ request: RoomDiscussionRequest?) {
        guard let request else { return }
        requestedDiscussion = nil
        detailRefreshID = UUID()
        path = [.detail(roomId: request.roomID)]
        presentReading(roomId: request.roomID, discussion: request.target)
    }

    private func handleRoomLeft(_ roomId: String) {
        listViewModel.removeRoom(roomId: roomId)
        // 요청이 끝나기 전에 다른 방으로 이동했을 수 있다. 해당 방을 보고 있을 때만 목록으로 돌아간다.
        if selectedRoomID == roomId {
            path.removeAll()
        } else if path.last == .detail(roomId: roomId) {
            path.removeAll()
        }
    }
}
