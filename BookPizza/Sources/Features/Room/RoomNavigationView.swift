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

    private let detailForRoom: @MainActor (String) -> RoomDetailDisplayData?
    private let coverAssetNameForBook: (String) -> String?
    private let onReadBook: (String) -> Void
    private let onOpenBook: (String) -> Void
    private let onOpenSettings: (String) -> Void
    private let onWriteReview: (String) -> Void
    private let onOpenAllDiscussions: (String) -> Void
    private let onOpenDiscussion: (String, Int) -> Void
    private let onCreateRoom: () -> Void
    private let onJoinWithCode: () -> Void

    private enum Route: Hashable {
        case detail(roomId: String)
    }

    // TODO: 앱 호출부에서 로그인 사용자의 방 목록·ID별 상세 조회 결과와 목적지 이동 동작을 주입한다.
    init(
        listViewModel: RoomListViewModel,
        detailForRoom: @escaping @MainActor (String) -> RoomDetailDisplayData? = { _ in nil },
        coverAssetNameForBook: @escaping (String) -> String? = { _ in nil },
        onReadBook: @escaping (String) -> Void = { _ in },
        onOpenBook: @escaping (String) -> Void = { _ in },
        onOpenSettings: @escaping (String) -> Void = { _ in },
        onWriteReview: @escaping (String) -> Void = { _ in },
        onOpenAllDiscussions: @escaping (String) -> Void = { _ in },
        onOpenDiscussion: @escaping (String, Int) -> Void = { _, _ in },
        onCreateRoom: @escaping () -> Void = {},
        onJoinWithCode: @escaping () -> Void = {}
    ) {
        _listViewModel = State(initialValue: listViewModel)
        self.detailForRoom = detailForRoom
        self.coverAssetNameForBook = coverAssetNameForBook
        self.onReadBook = onReadBook
        self.onOpenBook = onOpenBook
        self.onOpenSettings = onOpenSettings
        self.onWriteReview = onWriteReview
        self.onOpenAllDiscussions = onOpenAllDiscussions
        self.onOpenDiscussion = onOpenDiscussion
        self.onCreateRoom = onCreateRoom
        self.onJoinWithCode = onJoinWithCode
    }

    /// 로그인·Service 연결 전의 앱 진입점에서는 빈 목록으로 시작한다.
    init() {
        self.init(listViewModel: RoomListViewModel())
    }

    var body: some View {
        NavigationStack(path: $path) {
            RoomListView(
                viewModel: listViewModel,
                onOpenRoom: { path.append(.detail(roomId: $0)) },
                onReadBook: onReadBook,
                onCreateRoom: onCreateRoom,
                onJoinWithCode: onJoinWithCode
            )
            .navigationDestination(for: Route.self) { route in
                switch route {
                case let .detail(roomId):
                    detailDestination(roomId: roomId)
                }
            }
        }
    }

    @ViewBuilder
    private func detailDestination(roomId: String) -> some View {
        if let detail = detailForRoom(roomId), detail.id == roomId {
            RoomDetailView(
                viewModel: RoomDetailViewModel(detail: detail),
                coverAssetName: coverAssetNameForBook(detail.bookId),
                onReadBook: onReadBook,
                onOpenBook: onOpenBook,
                onOpenSettings: onOpenSettings,
                onWriteReview: onWriteReview,
                onOpenAllDiscussions: onOpenAllDiscussions,
                onOpenDiscussion: onOpenDiscussion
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
}
