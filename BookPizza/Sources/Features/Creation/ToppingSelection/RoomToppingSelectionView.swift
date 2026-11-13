//
//  RoomToppingSelectionView.swift
//  BookPizza
//

import Accessibility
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
    @Environment(\.voiceOverLocalization) private var voiceOver
    @State private var viewModel: RoomToppingSelectionViewModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverEnabled
    @AccessibilityFocusState(for: .voiceOver) private var isTitleFocused: Bool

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
                .accessibilityLabel(dismissAccessibilityLabel)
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
        .accessibilityLabel(voiceOver("creation.topping.heading", "\(viewModel.roomName), 토핑 선택. 토핑을 하나 선택한 뒤 \(completeAccessibilityLabel) 버튼을 눌러 주세요."))
        .accessibilityFocused($isTitleFocused)
        .task {
            if isVoiceOverEnabled { isTitleFocused = true }
        }
    }

    private var selectionSection: some View {
        VStack(alignment: .leading, spacing: Layout.descriptionToGridSpacing) {
            VStack(alignment: .leading, spacing: Layout.descriptionSpacing) {
                Text("토핑을 선택해 주세요.")
                    .font(Font.Pretendard.title2)
                    .tracking(-0.36)
                    .foregroundStyle(Color.textPrimary)
                    .accessibilityHidden(true)

                // 좁은 화면에서는 단어 중간이 아니라 문장 단위로 줄을 바꾼다
                Text(windowLayout.usesCompactLayout
                     ? "선택한 토핑의 색으로 책에 코멘트를 달 수 있어요.\n다른 회원과 중복 선택은 불가능하며,\n나중에 설정에서 다시 고를 수 있어요."
                     : "선택한 토핑의 색으로 책에 코멘트를 달 수 있어요.\n다른 회원과 중복 선택은 불가능하며, 나중에 설정에서 다시 고를 수 있어요.")
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(voiceOver("creation.topping.description", "선택한 토핑의 색으로 책에 코멘트를 달 수 있어요. 다른 회원과 중복 선택은 불가능하며, 나중에 설정에서 다시 고를 수 있어요."))
            }

            toppingContent
        }
    }

    @ViewBuilder
    private var toppingContent: some View {
        switch viewModel.loadState {
        case .idle, .loading:
            VStack(spacing: 8) {
                DoughLoadingIndicator()
                Text("토핑 정보 불러오는 중")
            }
                .accessibilityElement(children: .ignore)
                .font(Font.Pretendard.caption)
                .frame(maxWidth: .infinity, minHeight: Layout.gridMinimumHeight)
                .accessibilityLabel(voiceOver("creation.topping.loading", "토핑 정보 불러오는 중"))

        case .failed:
            ContentUnavailableView {
                Label("토핑 정보를 불러오지 못했어요.", systemImage: "wifi.exclamationmark")
                    .accessibilityLabel(voiceOver("creation.topping.loadFailed", "토핑 정보를 불러오지 못했어요."))
            } actions: {
                Button("다시 시도") {
                    Task { await viewModel.retryLoading() }
                }
                .accessibilityLabel(voiceOver("room.list.loading.retry", "다시 시도"))
            }
            .frame(maxWidth: .infinity, minHeight: Layout.gridMinimumHeight)

        case .loaded:
            LazyVGrid(columns: gridColumns, spacing: Layout.rowSpacing) {
                ForEach(RoomCardCharacter.toppingSelectionOrder, id: \.self) { character in
                    RoomToppingSelectionCardView(
                        character: character,
                        state: viewModel.state(for: character),
                        action: { selectTopping(character) }
                    )
                }
            }
            .disabled(viewModel.submissionState == .submitting)
        }
    }

    private func selectTopping(_ character: RoomCardCharacter) {
        let previousSelection = viewModel.selectedCharacter
        viewModel.select(character)
        guard isVoiceOverEnabled, previousSelection != viewModel.selectedCharacter else { return }

        let message = viewModel.selectedCharacter.map { character in
            voiceOver("creation.topping.announcement.selected", "\(character.nickname) 토핑을 선택했어요. \(completeAccessibilityLabel) 버튼으로 진행할 수 있어요.")
        } ?? voiceOver("creation.topping.announcement.cleared", "토핑 선택을 해제했어요. 완료하려면 토핑을 하나 선택해 주세요.")
        AccessibilityNotification.Announcement(message).post()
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
        .accessibilityLabel(completeAccessibilityLabel)
        .accessibilityValue(completeAccessibilityValue)
        .padding(.horizontal, windowLayout.horizontalPadding)
        .padding(.vertical, Layout.bottomButtonPadding)
        .background(Color.surfaceCanvas)
    }

    private var completeAccessibilityLabel: String {
        switch viewModel.mode {
        case .create: voiceOver("creation.topping.create.complete", "방 만들기 완료")
        case .join: voiceOver("creation.topping.join.complete", "방 입장하기")
        case .edit: voiceOver("creation.topping.edit.complete", "토핑 변경 저장")
        }
    }

    private var completeAccessibilityValue: String {
        if viewModel.submissionState == .submitting { return voiceOver("creation.topping.submitting", "처리 중") }
        switch viewModel.loadState {
        case .idle, .loading:
            return voiceOver("creation.topping.waiting", "토핑 정보를 불러오는 중이에요.")
        case .failed:
            return voiceOver("creation.topping.retryRequired", "토핑 정보를 다시 불러와야 해요.")
        case .loaded:
            guard let selectedCharacter = viewModel.selectedCharacter else {
                return voiceOver("creation.topping.selectionRequired", "토핑을 하나 선택해야 해요.")
            }
            return voiceOver("creation.topping.selected", "선택한 토핑: \(selectedCharacter.nickname)")
        }
    }

    private var dismissAccessibilityLabel: String {
        switch viewModel.mode {
        case .create: voiceOver("creation.topping.create.close", "방 만들기 닫기")
        case .join: voiceOver("creation.topping.join.close", "방 입장 닫기")
        case .edit: voiceOver("creation.topping.edit.close", "방 설정으로 돌아가기")
        }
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
