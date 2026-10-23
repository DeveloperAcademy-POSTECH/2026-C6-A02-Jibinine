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
struct RoomNavigationView: View {
    @State private var listViewModel: RoomListViewModel
    @Binding private var requestedRoomID: Room.ID?
    @State private var path: [Route] = []
    @State private var navigationSessionID = UUID()
    /// 초대코드 입력 다이얼로그 표시 여부
    @State private var showsJoinWithCode = false
    /// 방 만들기 전체 화면 표시 여부
    @State private var showsCreation = false
    /// 방 만들기를 마치고 "입장하기"를 누른 방 (모달이 닫힌 뒤 상세로 이동)
    @State private var createdRoomIdToOpen: String?
    /// 바뀔 때마다 목록을 다시 불러옴 (화면이 나타날 때도 한 번 실행)
    @State private var refreshRequestID = UUID()
    /// 처음 목록을 다 불러오기 전에는 빈 상태 대신 로딩을 보여준다
    @State private var hasLoadedRooms = false
    @State private var showsLoadError = false
    /// 책 읽기에서 돌아오면 바꿔서 방 상세를 새로 불러옴 (진도 반영)
    @State private var detailRefreshID = UUID()
    /// 읽기 화면에서 막 돌아온 방 → 완독 여부 확인 (readingCompletion)
    @State private var completionCheckRoomId: String?
    /// 부모 탭이 다시 그려져도 같은 Service(Mock actor 포함)를 유지
    @State private var services: AppServices

    private let userId: String
    private let detailForRoom: (@MainActor (String) -> RoomDetailDisplayData?)?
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
        listViewModel: RoomListViewModel,
        userId: String,
        services: AppServices,
        requestedRoomID: Binding<Room.ID?> = .constant(nil),
        detailForRoom: (@MainActor (String) -> RoomDetailDisplayData?)? = nil,
        coverAssetNameForBook: @escaping (String) -> String? = { _ in nil }
    ) {
        _listViewModel = State(initialValue: listViewModel)
        _requestedRoomID = requestedRoomID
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
        NavigationStack(path: $path) {
            RoomListView(
                viewModel: listViewModel,
                onOpenRoom: { path.append(.detail(roomId: $0)) },
                onReadBook: openReading,
                onCreateRoom: { showsCreation = true },
                onJoinWithCode: { showsJoinWithCode = true }
            )
            .overlay {
                if loadsFromService && !hasLoadedRooms {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.surfaceCanvas.ignoresSafeArea())
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case let .detail(roomId):
                    detailDestination(roomId: roomId)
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
        .id(navigationSessionID)
        // 탭 바는 목록(경로가 빈 상태)에서만 보여 준다 (상세·대화의 장·책 읽기·방 설정에서는 숨김)
        // 상세 화면마다 숨기면 뒤로 갈 때 전환이 끝난 뒤에야 탭 바가 다시 나타나 깜빡이고 화면이 튀므로,
        // 여기서 path로 한 번에 제어해서 뒤로 가기가 시작되는 순간 탭 바가 다시 보이게 한다
        .toolbar(path.isEmpty ? .visible : .hidden, for: .tabBar)
        // 책 읽기에서 돌아오면 진도가 바뀌었으니 상세와 목록을 다시 불러온다
        .onChange(of: path) { oldPath, newPath in
            if oldPath.last?.isReading == true, newPath.last?.isReading != true {
                detailRefreshID = UUID()
                refreshRequestID = UUID()
                if case let .reading(roomId, _) = oldPath.last {
                    completionCheckRoomId = roomId
                }
            }
        }
        // 마지막 쪽까지 읽고 돌아왔으면 완독 처리 → 완독 화면(별점·한줄평)
        .readingCompletion(
            roomId: $completionCheckRoomId,
            userID: userId,
            services: services,
            onFinished: {
                detailRefreshID = UUID()
                refreshRequestID = UUID()
            }
        )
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
                path.append(.detail(roomId: room.id))
            }
        )
        .environment(\.services, services)
        // 탭이 보일 때마다, 그리고 refreshRequestID가 바뀔 때마다 목록을 다시 불러온다
        .onChange(of: requestedRoomID, initial: true) { _, roomID in
            openRequestedRoomIfNeeded(roomID)
        }
        .task(id: refreshRequestID) { await loadRooms() }
        .alert("방 목록을 불러오지 못했어요.", isPresented: $showsLoadError) {
            Button("다시 시도") { refreshRequestID = UUID() }
            Button("확인", role: .cancel) {}
        } message: {
            Text("잠시 후 다시 시도해 주세요.")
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
                backButtonTitle: "목록으로 돌아가기"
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
                Button("목록으로 돌아가기") { path.removeAll() }
                    .font(Font.Pretendard.headline)
            }
            .foregroundStyle(Color.textSecondary)
            .background(Color.surfaceCanvas.ignoresSafeArea())
            .navigationTitle("교환독서")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
        }
    }

    private func openReading(_ roomId: String) {
        path.append(.reading(roomId: roomId))
    }

    /// 대화 카드 → 읽기 화면에서 그 대화의 쪽을 펼치고 대화를 연다
    private func openDiscussion(roomId: String, discussionId: String, page: Int) {
        path.append(.reading(roomId: roomId, discussion: ReadingDiscussionTarget(discussionID: discussionId, page: page)))
    }

    private func loadRooms() async {
        guard loadsFromService else { return }
        do {
            try await listViewModel.reloadRooms(using: loader)
        } catch is CancellationError {
            return
        } catch {
            if !Task.isCancelled { showsLoadError = true }
        }
        hasLoadedRooms = true
    }

    private func finishCreationPresentation() {
        // 모달이 완전히 닫힌 뒤 상세로 이동해 두 화면의 전환이 겹치지 않게 한다.
        if let roomId = createdRoomIdToOpen {
            createdRoomIdToOpen = nil
            path.append(.detail(roomId: roomId))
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
        refreshRequestID = UUID()
        path = [.detail(roomId: roomID)]
    }

    private func handleRoomLeft(_ roomId: String) {
        listViewModel.removeRoom(roomId: roomId)
        // 요청이 끝나기 전에 다른 방으로 이동했을 수 있다. 해당 방을 보고 있을 때만 목록으로 돌아간다.
        if path.last == .detail(roomId: roomId) {
            path.removeAll()
            // 설정의 Bool 목적지는 path 밖에 있으므로 스택도 새로 만들어 함께 닫는다.
            // 목록 ViewModel은 유지해 검색어·필터와 다른 방 목록을 보존한다.
            navigationSessionID = UUID()
        }
    }
}
