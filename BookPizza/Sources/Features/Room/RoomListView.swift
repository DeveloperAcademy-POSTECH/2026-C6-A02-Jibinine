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
    @FocusState private var isSearchFocused: Bool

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
                VStack(alignment: .leading, spacing: RoomListStyle.spacing) {
                    HStack(spacing: 20) {
                        statusFilter
                        searchField
                    }

                    if viewModel.hasSearchText {
                        Text("검색 결과 \(viewModel.visibleCards.count)개")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    if viewModel.visibleCards.isEmpty {
                        emptyState
                    } else {
                        LazyVGrid(columns: columns(for: geometry.size.width), alignment: .leading, spacing: RoomListStyle.spacing) {
                            ForEach(viewModel.visibleCards) { card in
                                RoomCardView(data: card, onOpenRoom: onOpenRoom, onReadBook: onReadBook)
                            }
                        }
                    }
                }
                .padding(.horizontal, RoomListStyle.horizontalPadding)
                .padding(.vertical, RoomListStyle.spacing)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(RoomListStyle.background.ignoresSafeArea())
        .navigationTitle("교환독서")
    }

    private var statusFilter: some View {
        Menu {
            Picker("방 상태", selection: $viewModel.selectedFilter) {
                ForEach(RoomListFilter.allCases) { filter in
                    Text(filter.title).tag(filter)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(viewModel.selectedFilter.title)
                // TODO: 디자이너가 필터 아이콘을 제공하면 시스템 심볼을 교체한다.
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .font(.body)
            .foregroundStyle(RoomListStyle.accent)
            .padding(.horizontal, 12)
            .frame(minHeight: 48)
            .glassEffect(.regular.interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel("방 상태 필터")
        .accessibilityValue(viewModel.selectedFilter.title)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .accessibilityHidden(true)

            TextField("책 제목 또는 방 이름 검색", text: $viewModel.searchText)
                .font(.body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($isSearchFocused)
                .accessibilityLabel("책 제목 또는 방 이름 검색")

            if !viewModel.searchText.isEmpty {
                Button {
                    viewModel.searchText = ""
                    isSearchFocused = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("검색어 지우기")
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
        // TODO: 공통 폰트·아이콘이 제공되면 검색창의 시스템 폰트와 심볼을 교체한다.
        .glassEffect(.regular, in: .capsule)
    }

    @ViewBuilder
    private var emptyState: some View {
        if viewModel.hasSearchText {
            ContentUnavailableView(
                "검색 결과가 없어요.",
                systemImage: "magnifyingglass",
                description: Text("검색어나 상태 필터를 바꿔 보세요.")
            )
            .frame(maxWidth: .infinity, minHeight: 240)
        } else if !viewModel.cards.isEmpty, viewModel.selectedFilter != .all {
            ContentUnavailableView(
                viewModel.selectedFilter.emptyTitle,
                systemImage: "books.vertical",
                description: Text("다른 상태의 방도 확인해 보세요.")
            )
            .frame(maxWidth: .infinity, minHeight: 240)
        } else {
            ContentUnavailableView(
                "표시할 교환독서 방이 없어요.",
                systemImage: "books.vertical",
                description: Text("새로운 교환독서를 시작해 보세요.")
            )
            .frame(maxWidth: .infinity, minHeight: 240)
        }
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
    // TODO: 공통 디자인 토큰이 제공되면 필터의 강조색을 교체한다.
    static let accent = Color(red: 0.597, green: 0.410, blue: 0.283)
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
                HStack {
                    Text(lastAction)
                    Spacer()
                    Menu("Preview 데이터") {
                        Button("방 목록") { viewModel.updateCards(RoomListPreviewData.cards) }
                        Button("완독 방 없는 목록") {
                            viewModel.updateCards(RoomListPreviewData.cards.filter { $0.status != .finished })
                        }
                        Button("빈 목록") {
                            viewModel.searchText = ""
                            viewModel.selectedFilter = .all
                            viewModel.updateCards([])
                        }
                    }
                }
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
