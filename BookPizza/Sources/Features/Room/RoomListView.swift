//
//  RoomListView.swift
//  BookPizza
//
//  Created by kosoobin on 10/6/26.
//

import SwiftUI

/// 교환독서 탭 (방 리스트)
struct RoomListView: View {
    @State private var viewModel: RoomListViewModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let onOpenRoom: (String) -> Void
    private let onReadBook: (String) -> Void

    init(
        viewModel: RoomListViewModel,
        onOpenRoom: @escaping (String) -> Void,
        onReadBook: @escaping (String) -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onOpenRoom = onOpenRoom
        self.onReadBook = onReadBook
    }

    /// 데이터 연결 전에도 기존 교환독서 탭에서 빈 목록으로 사용할 수 있다.
    init() {
        // TODO: 로그인 사용자와 데이터 조회를 연결할 때 앱 진입점에서 ViewModel과 화면 이동을 주입한다.
        self.init(viewModel: RoomListViewModel(), onOpenRoom: { _ in }, onReadBook: { _ in })
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                // TODO: 다음 목록 작업에서 검색·상태 필터와 빈 목록 안내를 추가한다.
                LazyVGrid(columns: columns(for: geometry.size.width), alignment: .leading, spacing: RoomListStyle.spacing) {
                    ForEach(viewModel.cards) { card in
                        RoomCardView(data: card, onOpenRoom: onOpenRoom, onReadBook: onReadBook)
                    }
                }
                .padding(.horizontal, RoomListStyle.horizontalPadding)
                .padding(.vertical, RoomListStyle.spacing)
            }
        }
        .background(RoomListStyle.background.ignoresSafeArea())
        .navigationTitle("교환독서")
    }

    private func columns(for width: CGFloat) -> [GridItem] {
        let contentWidth = max(0, width - RoomListStyle.horizontalPadding * 2)
        let twoColumnWidth = RoomListStyle.minimumCardWidth * 2 + RoomListStyle.spacing
        let count = !dynamicTypeSize.isAccessibilitySize && contentWidth >= twoColumnWidth ? 2 : 1
        return Array(repeating: GridItem(.flexible(), spacing: RoomListStyle.spacing, alignment: .top), count: count)
    }
}

private enum RoomListStyle {
    static let horizontalPadding: CGFloat = 32
    static let spacing: CGFloat = 16
    /// 카드 내부의 가로 콘텐츠 447pt와 좌우 여백 40pt를 합친 최소 너비.
    static let minimumCardWidth: CGFloat = 487
    // TODO: 공통 디자인 토큰이 제공되면 목록의 배경색을 교체한다.
    static let background = Color(red: 0.9775, green: 0.9685, blue: 0.9625)
}

#if DEBUG
private struct RoomListPreview: View {
    @State private var viewModel = RoomListViewModel(cards: RoomListPreviewData.cards)
    @State private var lastAction = "버튼을 눌러 전달되는 방 ID를 확인하세요."

    var body: some View {
        NavigationStack {
            RoomListView(
                viewModel: viewModel,
                onOpenRoom: { lastAction = "방 들어가기: \($0)" },
                onReadBook: { lastAction = "책 읽기: \($0)" }
            )
            .safeAreaInset(edge: .bottom) {
                Text(lastAction)
                    .font(.footnote)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(.regularMaterial)
            }
        }
    }
}

#Preview("방 목록 · 세로", traits: .fixedLayout(width: 834, height: 1210)) {
    RoomListPreview()
}

#Preview("방 목록 · 가로", traits: .fixedLayout(width: 1210, height: 834)) {
    RoomListPreview()
}
#endif
