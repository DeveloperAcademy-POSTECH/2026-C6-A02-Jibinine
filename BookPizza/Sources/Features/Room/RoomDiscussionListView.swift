//
//  RoomDiscussionListView.swift
//  BookPizza
//
//  Created by kosoobin on 10/20/26.
//

import SwiftUI

/// 대화의 장 전체보기. 방의 대화를 최근 활동순으로 모두 보여준다.
/// - 화면이 보일 때마다 다시 불러온다 (읽기 화면에서 대화를 만들거나 댓글을 달고 돌아온 경우 반영)
/// - 보고 있는 동안: 당겨서 새로고침, 이 방에 새 대화의 장·댓글 알림이 오면 자동으로 다시 불러온다
/// - 카드를 누르면 onOpenDiscussion(대화 ID, 쪽) → 읽기 화면에서 그 쪽을 펼치고 대화를 연다
struct RoomDiscussionListView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.appWindowLayout) private var windowLayout
    private enum LoadState {
        case loading, loaded, failed
    }

    @State private var discussions: [RoomDiscussionDisplayData] = []
    @State private var loadState: LoadState = .loading
    @State private var reloadID = UUID()
    /// 지금 화면에 보이는지 (책 읽기를 위에 띄우면 false. 돌아오면 .task가 어차피 다시 불러온다)
    @State private var isVisible = false
    /// 당겨서 새로고침 실패 안내 (이미 보이는 목록은 그대로 둔다)
    @State private var showsRefreshError = false
    /// 앱 단위 알림함 (새 대화의 장·댓글 알림을 받는 데 씀. 프리뷰에서는 nil)
    @Environment(NotificationInbox.self) private var notificationInbox: NotificationInbox?

    private let roomId: String
    private let loader: RoomDetailLoader
    private let onOpenDiscussion: (String, Int) -> Void

    init(roomId: String, loader: RoomDetailLoader, onOpenDiscussion: @escaping (String, Int) -> Void) {
        self.roomId = roomId
        self.loader = loader
        self.onOpenDiscussion = onOpenDiscussion
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    Text("대화의 장")
                        .font(Font.Pretendard.display)
                        .tracking(-0.56)
                        .foregroundStyle(Color.textPrimary)
                        .accessibilityLabel(voiceOver("room.discussion.heading", "대화의 장"))
                        .accessibilityAddTraits(.isHeader)

                    content
                }
                .padding(.horizontal, windowLayout.horizontalPadding)
                .padding(.top, windowLayout.contentTopPadding(iPad: 48))
                .padding(.bottom, 32)
                // 대화가 없을 때 안내 문구가 남은 화면의 가운데에 오도록 최소 높이 = 화면 높이
                .frame(maxWidth: .infinity, minHeight: geometry.size.height, alignment: .topLeading)
            }
        }
        .refreshable {
            // 새로고침 중 화면이 다시 그려지면 SwiftUI가 이 작업을 취소해 로딩이 중간에 끊긴다.
            // 별도 Task는 취소를 이어받지 않으므로 끝까지 불러오고, 그동안 스피너도 유지된다. (HomeView와 같은 방식)
            await Task { await load(showsRefreshError: true) }.value
        }
        .background(Color.surfaceCanvas.ignoresSafeArea())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .minimalNavigationBackButtonTitle()
        // 화면이 나타날 때마다 실행됨 → 읽기 화면에서 돌아오면 새 대화·댓글 수가 반영됨
        .task(id: reloadID) { await load() }
        // 보고 있는 동안 이 방에 새 대화의 장·댓글 알림이 오면 다시 불러온다
        // 안 보일 때(책 읽기를 위에 띄움)는 무시: 돌아오면 위의 .task가 다시 불러오므로 따로 기억할 필요가 없다
        .onChange(of: notificationInbox?.latestDiscussionActivityEvent) { _, event in
            guard isVisible, let event, event.roomIDs.contains(roomId) else { return }
            Task { await load() }
        }
        .onAppear { isVisible = true }
        .onDisappear { isVisible = false }
        .alert("대화를 새로고침하지 못했어요.", isPresented: $showsRefreshError) {
            Button("확인", role: .cancel) {}
        } message: {
            Text("잠시 후 다시 시도해 주세요.")
        }
    }

    @ViewBuilder
    private var content: some View {
        switch loadState {
        case .loading where discussions.isEmpty:
            Color.clear
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(voiceOver("room.discussion.loading", "대화를 불러오는 중이에요"))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed where discussions.isEmpty:
            VStack(spacing: 16) {
                Text("대화를 불러오지 못했어요.")
                    .accessibilityLabel(voiceOver("room.discussion.loadFailed", "대화를 불러오지 못했어요."))
                    .font(Font.Pretendard.body)
                    .foregroundStyle(Color.textSecondary)
                Button("다시 시도") { reloadID = UUID() }
                    .accessibilityLabel(voiceOver("room.list.loading.retry", "다시 시도"))
                    .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        default:
            if discussions.isEmpty {
                Text("아직 대화의 장이 없어요.")
                    .accessibilityLabel(voiceOver("room.discussion.empty", "아직 대화의 장이 없어요."))
                    .font(Font.Pretendard.body)
                    .foregroundStyle(Color.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                LazyVStack(spacing: 16) {
                    ForEach(discussions) { discussion in
                        RoomDiscussionListCardView(data: discussion) {
                            onOpenDiscussion(discussion.id, discussion.page)
                        }
                    }
                }
            }
        }
    }

    /// - showsRefreshError: 당겨서 새로고침일 때만 true. 이미 목록이 보이는 상태에서 실패하면 알럿으로 알린다
    ///   (목록이 비어 있으면 본문의 "다시 시도" 화면이 대신 보인다)
    private func load(showsRefreshError: Bool = false) async {
        loadState = .loading
        do {
            discussions = try await PerformanceSignpost.measureLoading("RoomDiscussionListLoad") {
                try await loader.loadDiscussions(roomId: roomId)
            }
            loadState = .loaded
        } catch is CancellationError {
            return
        } catch {
            loadState = .failed
            if showsRefreshError, !discussions.isEmpty { self.showsRefreshError = true }
        }
    }
}
