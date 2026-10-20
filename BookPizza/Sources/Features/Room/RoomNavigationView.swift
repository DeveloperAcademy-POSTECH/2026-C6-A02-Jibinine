//
//  RoomNavigationView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/15/26.
//

import SwiftUI

/// 교환독서 탭의 목록 → 상세 이동을 관리한다. 데이터 조회와 다른 담당 화면은 외부에서 연결한다.
struct RoomNavigationView: View {
    @State private var listViewModel: RoomListViewModel
    @State private var path: [Route] = []
    @State private var navigationSessionID = UUID()
    /// 초대코드 입력 다이얼로그 표시 여부
    @State private var showsJoinWithCode = false
    /// 부모 탭이 다시 그려져도 같은 Service(Mock actor 포함)를 유지
    @State private var services: AppServices

    private let userId: String
    private let detailForRoom: @MainActor (String) -> RoomDetailDisplayData?
    private let coverAssetNameForBook: (String) -> String?
    private let onReadBook: (String) -> Void
    private let onWriteReview: (String) -> Void
    private let onOpenAllDiscussions: (String) -> Void
    private let onOpenDiscussion: (String, Int) -> Void
    private let onCreateRoom: () -> Void

    private enum Route: Hashable {
        case detail(roomId: String)
    }

    // TODO: 앱 호출부에서 로그인 사용자의 방 목록·ID별 상세 조회 결과와 목적지 이동 동작을 주입한다.
    init(
        listViewModel: RoomListViewModel,
        userId: String,
        services: AppServices,
        detailForRoom: @escaping @MainActor (String) -> RoomDetailDisplayData? = { _ in nil },
        coverAssetNameForBook: @escaping (String) -> String? = { _ in nil },
        onReadBook: @escaping (String) -> Void = { _ in },
        onWriteReview: @escaping (String) -> Void = { _ in },
        onOpenAllDiscussions: @escaping (String) -> Void = { _ in },
        onOpenDiscussion: @escaping (String, Int) -> Void = { _, _ in },
        onCreateRoom: @escaping () -> Void = {}
    ) {
        _listViewModel = State(initialValue: listViewModel)
        self.userId = userId
        _services = State(initialValue: services)
        self.detailForRoom = detailForRoom
        self.coverAssetNameForBook = coverAssetNameForBook
        self.onReadBook = onReadBook
        self.onWriteReview = onWriteReview
        self.onOpenAllDiscussions = onOpenAllDiscussions
        self.onOpenDiscussion = onOpenDiscussion
        self.onCreateRoom = onCreateRoom
    }

    /// 로그인·Service 연결 전의 앱 진입점에서는 빈 목록으로 시작한다.
    // TODO: 로그인 사용자 ID와 실제 Service는 앱 호출부(MainTabView)에서 주입한다.
    init() {
        self.init(listViewModel: RoomListViewModel(), userId: AppUser.mock.id, services: .mock)
    }

    var body: some View {
        NavigationStack(path: $path) {
            RoomListView(
                viewModel: listViewModel,
                onOpenRoom: { path.append(.detail(roomId: $0)) },
                onReadBook: onReadBook,
                onCreateRoom: onCreateRoom,
                onJoinWithCode: { showsJoinWithCode = true }
            )
            .navigationDestination(for: Route.self) { route in
                switch route {
                case let .detail(roomId):
                    detailDestination(roomId: roomId)
                }
            }
        }
        .id(navigationSessionID)
        // 초대코드 입력 → 토핑 선택 → 입장. 모달이 닫힌 뒤 방 상세로 이동 (방 만들기와 같은 흐름)
        .joinRoomWithCode(
            isPresented: $showsJoinWithCode,
            userID: userId,
            services: services,
            onEnterRoom: { room in
                path.append(.detail(roomId: room.id))
            }
        )
    }

    @ViewBuilder
    private func detailDestination(roomId: String) -> some View {
        if let sourceDetail = detailForRoom(roomId), sourceDetail.id == roomId {
            let detail = listViewModel.applyingSavedChanges(to: sourceDetail)
            RoomDetailView(
                viewModel: RoomDetailViewModel(detail: detail),
                coverAssetName: coverAssetNameForBook(detail.bookId),
                onReadBook: onReadBook,
                onWriteReview: onWriteReview,
                onOpenAllDiscussions: onOpenAllDiscussions,
                onOpenDiscussion: onOpenDiscussion,
                onRoomNameChanged: { roomId, name in
                    listViewModel.updateRoomName(roomId: roomId, name: name)
                },
                onCharacterChanged: { roomId, userId, character in
                    listViewModel.updateCharacter(roomId: roomId, userId: userId, character: character)
                },
                onRoomLeft: handleRoomLeft
            )
            .toolbar(.hidden, for: .tabBar)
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
            .toolbar(.hidden, for: .tabBar)
        }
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
