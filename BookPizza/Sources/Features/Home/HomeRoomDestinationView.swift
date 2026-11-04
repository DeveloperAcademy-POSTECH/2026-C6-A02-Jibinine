//
//  HomeRoomDestinationView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

import SwiftUI

/// 방 ID의 표시 정보를 준비한 뒤 기존 RoomDetailView를 재사용한다.
struct HomeRoomDestinationView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: HomeRoomDestinationViewModel
    /// 앱 단위 알림함 (방에 들어오면 이 방 알림을 읽음 처리)
    @Environment(NotificationInbox.self) private var notificationInbox: NotificationInbox?

    let coverAssetNameForBook: (String) -> String?
    let onDetailLoaded: (RoomDetailDisplayData) -> Void
    let onReadBook: (String) -> Void
    let onOpenAllDiscussions: (String) -> Void
    let onOpenDiscussion: (String, Int) -> Void
    let onRoomNameChanged: (String, String) -> Void
    let onCharacterChanged: (String, String, RoomCardCharacter) -> Void
    let onRoomLeft: (String) -> Void
    /// 불러오기 화면의 돌아가기 버튼 문구 (교환독서 탭에서는 "목록으로 돌아가기")
    let backButtonTitle: String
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
        backButtonTitle: String = "홈으로 돌아가기",
        onBack: (() -> Void)? = nil
    ) {
        _viewModel = State(initialValue: HomeRoomDestinationViewModel(roomId: roomId, loader: loader))
        self.coverAssetNameForBook = coverAssetNameForBook
        self.onDetailLoaded = onDetailLoaded
        self.onReadBook = onReadBook
        self.onOpenAllDiscussions = onOpenAllDiscussions
        self.onOpenDiscussion = onOpenDiscussion
        self.onRoomNameChanged = onRoomNameChanged
        self.onCharacterChanged = onCharacterChanged
        self.onRoomLeft = onRoomLeft
        self.backButtonTitle = backButtonTitle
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
                    onRoomLeft: onRoomLeft
                )
            } else {
                loadingContent
            }
        }
        .task {
            if let detail = await viewModel.loadIfNeeded() { onDetailLoaded(detail) }
        }
        // 방에 들어오면 이 방 알림을 읽음 처리 → 방 카드의 종이 꺼진다
        // 안 읽은 개수를 id로 둬서, 방 상세를 보고 있는 동안 새 알림이 와도 바로 다시 읽음 처리한다
        .task(id: notificationInbox?.unreadCount(inRoom: viewModel.roomId)) {
            guard let notificationInbox, notificationInbox.unreadCount(inRoom: viewModel.roomId) > 0 else { return }
            // 실패해도 다음에 방에 들어올 때 다시 시도되므로 따로 알리지 않는다
            try? await notificationInbox.markRoomAsRead(viewModel.roomId)
        }
    }

    private var loadingContent: some View {
        VStack(spacing: 24) {
            if viewModel.loadState == .failed {
                Text("방 정보를 불러오지 못했어요.")
                    .font(Font.Pretendard.title2)
                Button("다시 시도") {
                    Task {
                        if let detail = await viewModel.retry() { onDetailLoaded(detail) }
                    }
                }
                .buttonStyle(.borderedProminent)
            } else {
                ProgressView()
                Text("방 정보를 불러오는 중이에요.")
                    .font(Font.Pretendard.body)
            }
            Button(backButtonTitle) {
                if let onBack { onBack() } else { dismiss() }
            }
            .font(Font.Pretendard.headline)
        }
        .foregroundStyle(Color.textSecondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.surfaceCanvas.ignoresSafeArea())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}
