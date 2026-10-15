//
//  RoomDetailView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/15/26.
//

import SwiftUI

/// 교환독서 방 상세. 표시 정보와 화면 이동 동작을 외부에서 주입받는다.
struct RoomDetailView: View {
    @State private var viewModel: RoomDetailViewModel
    @Environment(\.dismiss) private var dismiss

    private let coverAssetName: String?
    private let onReadBook: (String) -> Void
    private let onOpenBook: (String) -> Void
    private let onOpenSettings: (String) -> Void
    private let onWriteReview: (String) -> Void
    private let onOpenAllDiscussions: (String) -> Void
    private let onOpenDiscussion: (String, Int) -> Void

    init(
        viewModel: RoomDetailViewModel,
        coverAssetName: String? = nil,
        onReadBook: @escaping (String) -> Void,
        onOpenBook: @escaping (String) -> Void,
        onOpenSettings: @escaping (String) -> Void,
        onWriteReview: @escaping (String) -> Void,
        onOpenAllDiscussions: @escaping (String) -> Void,
        onOpenDiscussion: @escaping (String, Int) -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        self.coverAssetName = coverAssetName
        self.onReadBook = onReadBook
        self.onOpenBook = onOpenBook
        self.onOpenSettings = onOpenSettings
        self.onWriteReview = onWriteReview
        self.onOpenAllDiscussions = onOpenAllDiscussions
        self.onOpenDiscussion = onOpenDiscussion
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                RoomDetailHeaderView(
                    data: viewModel.detail,
                    readingPeriodText: viewModel.readingPeriodText,
                    readButtonTitle: viewModel.readButtonTitle,
                    isRoomFinished: viewModel.isRoomFinished,
                    showsReviewButton: viewModel.showsReviewButton,
                    coverAssetName: coverAssetName,
                    // TODO: 읽는 중·책 상세 화면이 준비되면 호출하는 쪽에서 목적지를 연결한다.
                    onReadBook: { onReadBook(viewModel.detail.id) },
                    onOpenBook: { onOpenBook(viewModel.detail.bookId) },
                    // TODO: 개인 책 리뷰 작성 화면이 준비되면 책 ID로 연결한다.
                    onWriteReview: { onWriteReview(viewModel.detail.bookId) }
                )

                HStack(alignment: .top, spacing: 16) {
                    RoomParticipantsView(
                        roomId: viewModel.detail.id,
                        members: viewModel.detail.members,
                        overallProgress: viewModel.overallProgress,
                        myProgress: viewModel.myProgress,
                        myCharacter: viewModel.myMember?.character,
                        showsProgress: viewModel.showsProgress,
                        progressForMember: { viewModel.progress(for: $0) }
                    )

                    RoomDiscussionsView(
                        discussions: viewModel.discussionPreviews,
                        // TODO: 대화의 장 전체보기·상세 화면이 준비되면 호출하는 쪽에서 연결한다.
                        onOpenAllDiscussions: { onOpenAllDiscussions(viewModel.detail.id) },
                        onOpenDiscussion: { onOpenDiscussion($0.id, $0.page) }
                    )
                }
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 32)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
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
                // 기본 툴바 여백에 더해 본문의 좌우 32pt 여백과 맞춘다.
                .padding(.leading, 16)
            }
            .sharedBackgroundVisibility(.hidden)

            ToolbarItem(placement: .topBarTrailing) {
                // TODO: 방 설정 화면이 준비되면 호출하는 쪽에서 목적지를 연결한다.
                Button { onOpenSettings(viewModel.detail.id) } label: {
                    Image("gear")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(Color.iconPrimary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .buttonSizing(.flexible)
                .frame(width: 50, height: 50)
                .padding(.trailing, 16)
            }
            .sharedBackgroundVisibility(.hidden)
        }
    }
}

private struct RoomDetailPreview: View {
    @State private var scenario = RoomDetailPreviewData.Scenario.reading
    @State private var viewModel = RoomDetailViewModel(detail: RoomDetailPreviewData.reading)
    @State private var showsEmptyDiscussions = false

    init() {
        RoomPreviewFonts.registerIfNeeded()
    }

    var body: some View {
        VStack(spacing: 0) {
            NavigationStack {
                RoomDetailView(
                    viewModel: viewModel,
                    coverAssetName: RoomDetailPreviewData.readingCoverAssetName,
                    onReadBook: { _ in },
                    onOpenBook: { _ in },
                    onOpenSettings: { _ in },
                    onWriteReview: { _ in },
                    onOpenAllDiscussions: { _ in },
                    onOpenDiscussion: { _, _ in }
                )
            }

            // 실제 화면 밖에 두는 Preview 전용 상태 선택 메뉴.
            HStack(spacing: 20) {
                Menu {
                    Picker("Preview 상태", selection: $scenario) {
                        ForEach(RoomDetailPreviewData.Scenario.allCases) { scenario in
                            Text(scenario.rawValue).tag(scenario)
                        }
                    }
                } label: {
                    Text("Preview 상태: \(scenario.rawValue)")
                }

                Toggle("대화 없는 상태", isOn: $showsEmptyDiscussions)
                    .fixedSize()
            }
            .font(Font.Pretendard.caption)
            .padding(12)
        }
        .onChange(of: scenario) { _, _ in updatePreview() }
        .onChange(of: showsEmptyDiscussions) { _, _ in updatePreview() }
    }

    private func updatePreview() {
        viewModel.updateDetail(RoomDetailPreviewData.detail(
            for: scenario,
            discussions: showsEmptyDiscussions ? [] : nil
        ))
    }
}

#Preview("방 상세 · 세로", traits: .portrait) {
    RoomDetailPreview()
}

#Preview("방 상세 · 가로", traits: .landscapeRight) {
    RoomDetailPreview()
}
