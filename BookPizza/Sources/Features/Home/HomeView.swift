//
//  HomeView.swift
//  BookPizza
//
//  Created by kosoobin on 10/6/26.
//

import SwiftUI

/// 홈 탭. 다른 담당 화면으로의 이동은 호출하는 쪽에서 연결한다.
struct HomeView: View {
    @State private var viewModel: HomeViewModel
    private let coverAssetNameForRoom: (String) -> String?
    private let onReadBook: (String) -> Void
    private let onOpenRoom: (String) -> Void
    private let onCreateRoom: () -> Void
    private let onJoinWithCode: () -> Void

    // TODO: 홈의 화면 연결 단계에서 방 만들기·초대코드 참여 동작을 주입한다.
    init(
        viewModel: HomeViewModel,
        coverAssetNameForRoom: @escaping (String) -> String? = { _ in nil },
        onReadBook: @escaping (String) -> Void = { _ in },
        onOpenRoom: @escaping (String) -> Void = { _ in },
        onCreateRoom: @escaping () -> Void = {},
        onJoinWithCode: @escaping () -> Void = {}
    ) {
        _viewModel = State(initialValue: viewModel)
        self.coverAssetNameForRoom = coverAssetNameForRoom
        self.onReadBook = onReadBook
        self.onOpenRoom = onOpenRoom
        self.onCreateRoom = onCreateRoom
        self.onJoinWithCode = onJoinWithCode
    }

    /// Service 연결 전 앱에서는 목업 방을 노출하지 않고 빈 상태로 시작한다.
    init() {
        self.init(viewModel: HomeViewModel())
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    Text("홈")
                        .font(Font.Pretendard.display)
                        .tracking(-0.56)
                        .foregroundStyle(Color.textPrimary)

                    if let room = viewModel.selectedRoom {
                        HomeReadingRoomCard(
                            data: room,
                            rooms: viewModel.rooms,
                            coverAssetName: coverAssetNameForRoom(room.id),
                            onSelectRoom: { viewModel.selectRoom(id: $0) },
                            // TODO: 화면 연결 단계에서 읽는 중·방 상세 이동 동작을 주입한다.
                            onReadBook: onReadBook,
                            onOpenRoom: onOpenRoom
                        )
                        readingSupplementarySections
                    } else {
                        // 빈 상태는 가로에서만 알림을 오른쪽에 두고, 세로에서는 아래에 둔다.
                        HomeEmptyStateView(
                            usesLandscapeLayout: geometry.size.width > geometry.size.height,
                            onCreateRoom: onCreateRoom,
                            onJoinWithCode: onJoinWithCode
                        )
                    }
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 32)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
        .background(Color.surfaceCanvas.ignoresSafeArea())
        .navigationTitle("홈")
        .toolbar(.hidden, for: .navigationBar)
    }

    private var readingSupplementarySections: some View {
        HStack(alignment: .top, spacing: 32) {
            HomeSectionCard(title: "함께 구운 피자", iconName: "pizza") {
                HomeCompletedPizzasView(rooms: viewModel.completedRooms)
            }
            .frame(width: 330)

            HomeNotificationsEmptyCard(contentHeight: 413)
        }
    }
}

private struct HomePreview: View {
    @State private var viewModel = HomeViewModel(roomsByRecentReading: HomePreviewData.allRooms)

    init() {
        RoomPreviewFonts.registerIfNeeded()
    }

    var body: some View {
        VStack(spacing: 0) {
            NavigationStack {
                HomeView(
                    viewModel: viewModel,
                    coverAssetNameForRoom: HomePreviewData.coverAssetName
                )
            }

            Menu("Preview 상태") {
                Button("진행 중 · 완독 피자 있음") {
                    viewModel.updateRooms(roomsByRecentReading: HomePreviewData.allRooms)
                }
                Button("진행 중 · 완독 피자 없음") {
                    viewModel.updateRooms(roomsByRecentReading: HomePreviewData.rooms)
                }
                Button("완독한 방만 있음") {
                    viewModel.updateRooms(roomsByRecentReading: HomePreviewData.completedRooms)
                }
                Button("완독 피자 13개") {
                    viewModel.updateRooms(roomsByRecentReading: HomePreviewData.rooms + HomePreviewData.manyCompletedRooms)
                }
                Button("빈 상태") {
                    viewModel.updateRooms(roomsByRecentReading: [])
                }
            }
            .font(Font.Pretendard.caption)
            .padding(8)
        }
        .preferredColorScheme(.light)
    }
}

#Preview("홈 · 세로", traits: .portrait) {
    HomePreview()
}

#Preview("홈 · 가로", traits: .landscapeRight) {
    HomePreview()
}
