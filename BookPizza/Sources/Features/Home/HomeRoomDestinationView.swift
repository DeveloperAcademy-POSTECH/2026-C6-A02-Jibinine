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

    let coverAssetNameForBook: (String) -> String?
    let onDetailLoaded: (RoomDetailDisplayData) -> Void
    let onReadBook: (String) -> Void
    let onWriteReview: (String) -> Void
    let onOpenAllDiscussions: (String) -> Void
    let onOpenDiscussion: (String, Int) -> Void
    let onRoomNameChanged: (String, String) -> Void
    let onCharacterChanged: (String, String, RoomCardCharacter) -> Void
    let onRoomLeft: (String) -> Void
    /// 불러오기 화면의 돌아가기 버튼 문구 (교환독서 탭에서는 "목록으로 돌아가기")
    let backButtonTitle: String

    init(
        roomId: String,
        loader: RoomDetailLoader,
        coverAssetNameForBook: @escaping (String) -> String?,
        onDetailLoaded: @escaping (RoomDetailDisplayData) -> Void,
        onReadBook: @escaping (String) -> Void,
        onWriteReview: @escaping (String) -> Void,
        onOpenAllDiscussions: @escaping (String) -> Void,
        onOpenDiscussion: @escaping (String, Int) -> Void,
        onRoomNameChanged: @escaping (String, String) -> Void,
        onCharacterChanged: @escaping (String, String, RoomCardCharacter) -> Void,
        onRoomLeft: @escaping (String) -> Void,
        backButtonTitle: String = "홈으로 돌아가기"
    ) {
        _viewModel = State(initialValue: HomeRoomDestinationViewModel(roomId: roomId, loader: loader))
        self.coverAssetNameForBook = coverAssetNameForBook
        self.onDetailLoaded = onDetailLoaded
        self.onReadBook = onReadBook
        self.onWriteReview = onWriteReview
        self.onOpenAllDiscussions = onOpenAllDiscussions
        self.onOpenDiscussion = onOpenDiscussion
        self.onRoomNameChanged = onRoomNameChanged
        self.onCharacterChanged = onCharacterChanged
        self.onRoomLeft = onRoomLeft
        self.backButtonTitle = backButtonTitle
    }

    var body: some View {
        Group {
            if let detailViewModel = viewModel.detailViewModel {
                RoomDetailView(
                    viewModel: detailViewModel,
                    coverAssetName: coverAssetNameForBook(detailViewModel.detail.bookId),
                    onReadBook: onReadBook,
                    onWriteReview: onWriteReview,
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
            Button(backButtonTitle) { dismiss() }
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
