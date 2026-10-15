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

    init(
        viewModel: RoomDetailViewModel,
        coverAssetName: String? = nil,
        onReadBook: @escaping (String) -> Void,
        onOpenBook: @escaping (String) -> Void,
        onOpenSettings: @escaping (String) -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        self.coverAssetName = coverAssetName
        self.onReadBook = onReadBook
        self.onOpenBook = onOpenBook
        self.onOpenSettings = onOpenSettings
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                RoomDetailHeaderView(
                    data: viewModel.detail,
                    readingPeriodText: viewModel.readingPeriodText,
                    coverAssetName: coverAssetName,
                    // TODO: 읽는 중·책 상세 화면이 준비되면 호출하는 쪽에서 목적지를 연결한다.
                    onReadBook: { onReadBook(viewModel.detail.id) },
                    onOpenBook: { onOpenBook(viewModel.detail.bookId) }
                )

                RoomParticipantsView(
                    roomId: viewModel.detail.id,
                    members: viewModel.detail.members,
                    overallProgress: viewModel.overallProgress,
                    myProgress: viewModel.myProgress,
                    myCharacter: viewModel.myMember?.character,
                    progressForMember: { viewModel.progress(for: $0) }
                )
                .frame(maxWidth: .infinity, alignment: .leading)

                // TODO: 오른쪽 대화의 장 영역은 해당 UI 작업에서 추가한다.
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
    @State private var viewModel = RoomDetailViewModel(detail: RoomDetailPreviewData.reading)

    init() {
        RoomPreviewFonts.registerIfNeeded()
    }

    var body: some View {
        NavigationStack {
            RoomDetailView(
                viewModel: viewModel,
                coverAssetName: RoomDetailPreviewData.readingCoverAssetName,
                onReadBook: { _ in },
                onOpenBook: { _ in },
                onOpenSettings: { _ in }
            )
        }
    }
}

#Preview("방 상세 · 세로", traits: .portrait) {
    RoomDetailPreview()
}

#Preview("방 상세 · 가로", traits: .landscapeRight) {
    RoomDetailPreview()
}
