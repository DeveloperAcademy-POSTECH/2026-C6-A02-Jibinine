//
//  RoomCreationView.swift
//  BookPizza
//

import SwiftUI

/// 방 정보 입력과 교환독서 책 선택 화면
struct RoomCreationView: View {
    @State private var viewModel: RoomCreationViewModel

    private let coverAssetNames: [Book.ID: String]
    private let onBack: () -> Void
    private let onProceed: (String, Book) -> Void

    init(
        viewModel: RoomCreationViewModel,
        coverAssetNames: [Book.ID: String] = [:],
        onBack: @escaping () -> Void = {},
        onProceed: @escaping (String, Book) -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        self.coverAssetNames = coverAssetNames
        self.onBack = onBack
        self.onProceed = onProceed
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.titleToContentSpacing) {
                screenTitle
                formContent
            }
            .padding(.horizontal, Layout.horizontalPadding)
            .padding(.top, Layout.topPadding)
        }
        .analyticsScreen(.roomCreation)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            nextButton
        }
        .background(Color.surfaceCanvas.ignoresSafeArea())
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .task { await viewModel.loadIfNeeded() }
        .onDisappear(perform: viewModel.cancelPendingTasks)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(action: onBack) {
                    Image("x")
                        .renderingMode(.template)
                }
                .accessibilityLabel("닫기")
            }
        }
    }

    private var screenTitle: some View {
        Text("방 만들기")
            .font(Font.Pretendard.display)
            .tracking(-0.56)
            .foregroundStyle(Color.textPrimary)
            .accessibilityAddTraits(.isHeader)
    }

    private var formContent: some View {
        VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
            roomNameSection
            RoomCreationBookPickerView(
                viewModel: viewModel,
                coverAssetNames: coverAssetNames
            )
        }
    }

    private var roomNameSection: some View {
        VStack(alignment: .leading, spacing: Layout.labelSpacing) {
            Text("방 이름")
                .font(Font.Pretendard.title2)
                .tracking(-0.36)
                .foregroundStyle(Color.textPrimary)

            TextField(
                "최대 \(RoomCreationViewModel.maximumRoomNameLength)자",
                text: roomNameBinding
            )
            .font(Font.Pretendard.body)
            .foregroundStyle(Color.textPrimary)
            .padding(.horizontal, Layout.controlHorizontalPadding)
            .frame(maxWidth: .infinity, minHeight: Layout.controlHeight)
            .background(Color.surfaceInput, in: .rect(cornerRadius: Layout.controlCornerRadius))
            .accessibilityLabel("방 이름")
        }
    }

    private var nextButton: some View {
        Button("다음") {
            guard let book = viewModel.selectedBook else { return }
            onProceed(viewModel.trimmedRoomName, book)
        }
        .buttonStyle(.primary)
        .disabled(!viewModel.canProceed)
        .padding(.horizontal, Layout.horizontalPadding)
        .padding(.vertical, Layout.bottomButtonPadding)
        .background(Color.surfaceCanvas)
    }

    private var roomNameBinding: Binding<String> {
        Binding(
            get: { viewModel.roomName },
            set: { viewModel.updateRoomName($0) }
        )
    }
}

private extension RoomCreationView {
    enum Layout {
        static let horizontalPadding: CGFloat = 32
        static let topPadding: CGFloat = 48
        static let titleToContentSpacing: CGFloat = 32
        static let sectionSpacing: CGFloat = 32
        static let labelSpacing: CGFloat = 16
        static let controlHorizontalPadding: CGFloat = 20
        static let controlHeight: CGFloat = 52
        static let controlCornerRadius: CGFloat = 16
        static let bottomButtonPadding: CGFloat = 12
    }
}

#Preview("Default") {
    NavigationStack {
        RoomCreationView(
            viewModel: RoomCreationViewModel(userID: AppUser.mock.id, services: .mock),
            coverAssetNames: Book.mockCoverAssetNames,
            onProceed: { _, _ in }
        )
    }
}

#Preview("State 07") {
    NavigationStack {
        RoomCreationView(
            viewModel: RoomCreationViewModel(
                userID: AppUser.mock.id,
                services: .mock,
                roomName: "지빈이네",
                selectedBook: Book.mock
            ),
            coverAssetNames: Book.mockCoverAssetNames,
            onProceed: { _, _ in }
        )
    }
}

#Preview("State 09") {
    NavigationStack {
        RoomCreationView(
            viewModel: RoomCreationViewModel(
                userID: AppUser.mock.id,
                services: .mock,
                roomName: "지빈이네",
                selectionMode: .search
            ),
            coverAssetNames: Book.mockCoverAssetNames,
            onProceed: { _, _ in }
        )
    }
}
