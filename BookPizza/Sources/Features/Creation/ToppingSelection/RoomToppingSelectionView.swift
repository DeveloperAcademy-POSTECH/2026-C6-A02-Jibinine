//
//  RoomToppingSelectionView.swift
//  BookPizza
//

import SwiftUI

/// 방 생성자·초대 참여자·설정 변경에서 공유하는 토핑 선택 화면
struct RoomToppingSelectionView: View {
    private let content: RoomToppingSelectionContent

    init(
        viewModel: RoomToppingSelectionViewModel,
        onDismiss: @escaping () -> Void = {},
        onComplete: @escaping (RoomToppingSelectionViewModel.Completion) -> Void
    ) {
        content = RoomToppingSelectionContent(
            viewModel: viewModel,
            onDismiss: onDismiss,
            onComplete: onComplete
        )
    }

    var body: some View {
        AppLayoutReader { _ in content }
    }
}

private struct RoomToppingSelectionContent: View {
    @Environment(\.appWindowLayout) private var windowLayout
    @State private var viewModel: RoomToppingSelectionViewModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let onDismiss: () -> Void
    private let onComplete: (RoomToppingSelectionViewModel.Completion) -> Void

    init(
        viewModel: RoomToppingSelectionViewModel,
        onDismiss: @escaping () -> Void = {},
        onComplete: @escaping (RoomToppingSelectionViewModel.Completion) -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onDismiss = onDismiss
        self.onComplete = onComplete
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.headerToSectionSpacing) {
                screenTitle
                selectionSection
            }
            .padding(.horizontal, windowLayout.horizontalPadding)
            .padding(.top, windowLayout.contentTopPadding(iPad: 48))
        }
        .deferRoomJoinPushNavigation()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            completeButton
        }
        .background(Color.surfaceCanvas.ignoresSafeArea())
        .task { await viewModel.loadIfNeeded() }
        .alert("안내", isPresented: errorBinding) {
            Button("확인", role: .cancel) {
                viewModel.dismissError()
            }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(action: onDismiss) {
                    Image("x")
                        .renderingMode(.template)
                }
                .disabled(viewModel.submissionState == .submitting)
                .accessibilityLabel("닫기")
            }
        }
    }

    private var screenTitle: some View {
        Text(
            "\(Text(viewModel.roomName).foregroundStyle(Color.textAccent)) \(Text(viewModel.actionTitle).foregroundStyle(Color.textPrimary))"
        )
        .font(Font.Pretendard.display)
        .tracking(-0.56)
        .accessibilityAddTraits(.isHeader)
    }

    private var selectionSection: some View {
        VStack(alignment: .leading, spacing: Layout.descriptionToGridSpacing) {
            VStack(alignment: .leading, spacing: Layout.descriptionSpacing) {
                Text("토핑을 선택해 주세요.")
                    .font(Font.Pretendard.title2)
                    .tracking(-0.36)
                    .foregroundStyle(Color.textPrimary)

                Text("선택한 토핑의 색으로 책에 코멘트를 달 수 있어요.\n다른 회원과 중복 선택은 불가능하며, 나중에 설정에서 다시 고를 수 있어요.")
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            toppingContent
        }
    }

    @ViewBuilder
    private var toppingContent: some View {
        switch viewModel.loadState {
        case .idle, .loading:
            ProgressView("토핑 정보 불러오는 중")
                .font(Font.Pretendard.caption)
                .frame(maxWidth: .infinity, minHeight: Layout.gridMinimumHeight)

        case .failed:
            ContentUnavailableView {
                Label("토핑 정보를 불러오지 못했어요.", systemImage: "wifi.exclamationmark")
            } actions: {
                Button("다시 시도") {
                    Task { await viewModel.retryLoading() }
                }
            }
            .frame(maxWidth: .infinity, minHeight: Layout.gridMinimumHeight)

        case .loaded:
            LazyVGrid(columns: gridColumns, spacing: Layout.rowSpacing) {
                ForEach(RoomCardCharacter.toppingSelectionOrder, id: \.self) { character in
                    RoomToppingSelectionCardView(
                        character: character,
                        state: viewModel.state(for: character),
                        action: { viewModel.select(character) }
                    )
                }
            }
        }
    }

    private var completeButton: some View {
        Button {
            Task {
                guard let completion = await viewModel.submit() else { return }
                onComplete(completion)
            }
        } label: {
            if viewModel.submissionState == .submitting {
                HStack(spacing: 8) {
                    ProgressView()
                        .tint(Color.textOnAccent)
                    Text("처리 중")
                }
            } else {
                Text("완료")
            }
        }
        .buttonStyle(.primary)
        .disabled(!viewModel.canSubmit)
        .padding(.horizontal, windowLayout.horizontalPadding)
        .padding(.vertical, Layout.bottomButtonPadding)
        .background(Color.surfaceCanvas)
    }

    private var gridColumns: [GridItem] {
        let columnCount = dynamicTypeSize.isAccessibilitySize ? 2 : 3
        return Array(
            repeating: GridItem(.flexible(), spacing: !AppLayout.isPhone && windowLayout.isCompact ? 12 : Layout.columnSpacing),
            count: columnCount
        )
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { viewModel.errorMessage != nil },
            set: { isPresented in
                if !isPresented {
                    viewModel.dismissError()
                }
            }
        )
    }
}

private extension RoomToppingSelectionContent {
    enum Layout {
        static let headerToSectionSpacing: CGFloat = 32
        static let descriptionSpacing: CGFloat = 4
        static let descriptionToGridSpacing: CGFloat = 32
        static let columnSpacing: CGFloat = 32
        static let rowSpacing: CGFloat = 16
        static let gridMinimumHeight: CGFloat = 364
        static let bottomButtonPadding: CGFloat = 12
    }
}

#Preview("Host") {
    NavigationStack {
        RoomToppingSelectionView(
            viewModel: RoomToppingSelectionViewModel(
            mode: .create(
                roomName: "지빈이네",
                bookID: Book.mock.id,
                roomMode: .basic
            ),
                userID: AppUser.mock.id,
                services: .mock
            ),
            onComplete: { _ in }
        )
    }
}

#Preview("Invitee / Unselected") {
    NavigationStack {
        RoomToppingSelectionView(
            viewModel: RoomToppingSelectionViewModel(
                mode: .join(room: .mockReading),
                userID: "preview-invitee",
                services: .mock
            ),
            onComplete: { _ in }
        )
    }
}
