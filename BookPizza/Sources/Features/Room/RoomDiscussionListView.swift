//
//  RoomDiscussionListView.swift
//  BookPizza
//
//  Created by kosoobin on 10/20/26.
//

import SwiftUI

/// 대화의 장 전체보기. 방의 대화를 최근 활동순으로 모두 보여준다.
/// - 화면이 보일 때마다 다시 불러온다 (읽기 화면에서 대화를 만들거나 댓글을 달고 돌아온 경우 반영)
/// - 카드를 누르면 onOpenDiscussion(대화 ID, 쪽) → 읽기 화면에서 그 쪽을 펼치고 대화를 연다
struct RoomDiscussionListView: View {
    private enum LoadState {
        case loading, loaded, failed
    }

    @Environment(\.dismiss) private var dismiss
    @State private var discussions: [RoomDiscussionDisplayData] = []
    @State private var loadState: LoadState = .loading
    @State private var reloadID = UUID()

    private let roomId: String
    private let loader: RoomDetailLoader
    private let onOpenDiscussion: (String, Int) -> Void

    init(roomId: String, loader: RoomDetailLoader, onOpenDiscussion: @escaping (String, Int) -> Void) {
        self.roomId = roomId
        self.loader = loader
        self.onOpenDiscussion = onOpenDiscussion
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                Text("대화의 장")
                    .font(Font.Pretendard.display)
                    .tracking(-0.56)
                    .foregroundStyle(Color.textPrimary)
                    .accessibilityAddTraits(.isHeader)

                content
            }
            .padding(.horizontal, 32)
            .padding(.top, 48)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .analyticsScreen(.discussionList)
        .background(Color.surfaceCanvas.ignoresSafeArea())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(Color.iconPrimary)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .buttonSizing(.flexible)
                .frame(width: 50, height: 50)
                // 기본 툴바 여백에 더해 본문의 좌우 32pt 여백과 맞춘다 (방 상세와 같은 위치)
                .padding(.leading, 16)
                .accessibilityLabel("방 상세로 돌아가기")
            }
            .sharedBackgroundVisibility(.hidden)
        }
        // 화면이 나타날 때마다 실행됨 → 읽기 화면에서 돌아오면 새 대화·댓글 수가 반영됨
        .task(id: reloadID) { await load() }
    }

    @ViewBuilder
    private var content: some View {
        switch loadState {
        case .loading where discussions.isEmpty:
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 200)
        case .failed where discussions.isEmpty:
            VStack(spacing: 16) {
                Text("대화를 불러오지 못했어요.")
                    .font(Font.Pretendard.body)
                    .foregroundStyle(Color.textSecondary)
                Button("다시 시도") { reloadID = UUID() }
                    .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, minHeight: 200)
        default:
            if discussions.isEmpty {
                Text("아직 대화의 장이 없어요.")
                    .font(Font.Pretendard.body)
                    .foregroundStyle(Color.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 200)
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

    private func load() async {
        loadState = .loading
        do {
            discussions = try await loader.loadDiscussions(roomId: roomId)
            loadState = .loaded
        } catch is CancellationError {
            return
        } catch {
            loadState = .failed
        }
    }
}
