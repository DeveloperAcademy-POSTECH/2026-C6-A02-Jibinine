//
//  RoomCreationView.swift
//  BookPizza
//

import SwiftUI

/// 방 정보 입력과 교환독서 책 선택 화면
struct RoomCreationView: View {
    @State private var viewModel: RoomCreationViewModel
    @State private var isModeGuidePresented = false

    private let coverAssetNames: [Book.ID: String]
    private let onBack: () -> Void
    private let onProceed: (String, Book, RoomMode) -> Void

    init(
        viewModel: RoomCreationViewModel,
        coverAssetNames: [Book.ID: String] = [:],
        onBack: @escaping () -> Void = {},
        onProceed: @escaping (String, Book, RoomMode) -> Void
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
            HStack(alignment: .top, spacing: Layout.fieldSpacing) {
                roomNameSection
                    .frame(maxWidth: .infinity)
                roomModeSection
                    .frame(maxWidth: .infinity)
            }
            .zIndex(isModeGuidePresented ? 1 : 0)
            RoomCreationBookPickerView(
                viewModel: viewModel,
                coverAssetNames: coverAssetNames
            )
        }
    }

    private var roomModeSection: some View {
        VStack(alignment: .leading, spacing: Layout.labelSpacing) {
            HStack(spacing: Layout.modeLabelSpacing) {
                Text("모드 선택")
                    .font(Font.Pretendard.title2)
                    .tracking(-0.36)
                    .foregroundStyle(Color.textPrimary)

                Button {
                    isModeGuidePresented.toggle()
                } label: {
                    Image("question-mark")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: Layout.modeInfoIconSize, height: Layout.modeInfoIconSize)
                        .foregroundStyle(Color.iconSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("교환독서 모드 안내")
                .overlay(alignment: .leading) {
                    if isModeGuidePresented {
                        RoomModeGuideView()
                            .offset(
                                x: Layout.modeGuideHorizontalOffset,
                                y: Layout.modeGuideVerticalOffset
                            )
                            .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .leading)))
                            .zIndex(1)
                    }
                }
                .zIndex(2)
            }
            .zIndex(2)

            ZStack {
                HStack(spacing: Layout.modeControlSpacing) {
                    Text(viewModel.selectedRoomMode.title)
                        .font(Font.Pretendard.body)
                        .foregroundStyle(Color.textPrimary)

                    Spacer(minLength: 0)

                    Image("chevron-down")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: Layout.modeChevronSize, height: Layout.modeChevronSize)
                        .foregroundStyle(Color.iconSecondary)
                }
                .padding(.horizontal, Layout.controlHorizontalPadding)
                .frame(maxWidth: .infinity, minHeight: Layout.controlHeight)
                .background(
                    Color.surfaceInput,
                    in: .rect(cornerRadius: Layout.controlCornerRadius)
                )
                .accessibilityHidden(true)

                Menu {
                    ForEach(RoomMode.allCases, id: \.self) { mode in
                        Button {
                            isModeGuidePresented = false
                            viewModel.selectRoomMode(mode)
                        } label: {
                            Text(mode.title)
                        }
                    }
                } label: {
                    Color.clear
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(.rect)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .accessibilityLabel("교환독서 모드")
                .accessibilityValue(viewModel.selectedRoomMode.title)
            }
            .frame(maxWidth: .infinity, minHeight: Layout.controlHeight)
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
            onProceed(viewModel.trimmedRoomName, book, viewModel.selectedRoomMode)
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
        static let fieldSpacing: CGFloat = 32
        static let labelSpacing: CGFloat = 16
        static let modeLabelSpacing: CGFloat = 8
        static let modeControlSpacing: CGFloat = 12
        static let controlHorizontalPadding: CGFloat = 20
        static let controlHeight: CGFloat = 52
        static let controlCornerRadius: CGFloat = 16
        static let modeInfoIconSize: CGFloat = 20
        static let modeChevronSize: CGFloat = 24
        static let modeGuideHorizontalOffset: CGFloat = 28
        static let modeGuideVerticalOffset: CGFloat = 0
        static let bottomButtonPadding: CGFloat = 12
    }
}

private struct RoomModeGuideView: View {
    var body: some View {
        HStack(spacing: 0) {
            ModeGuideArrow()
                .fill(Color.surfaceCanvas)
                .frame(width: Layout.arrowWidth, height: Layout.arrowHeight)

            VStack(alignment: .leading, spacing: Layout.contentSpacing) {
                HStack(spacing: Layout.titleSpacing) {
                    Image("question-mark")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: Layout.titleIconSize, height: Layout.titleIconSize)

                    Text("교환독서 모드 안내")
                        .font(Font.Pretendard.headline)
                }
                .foregroundStyle(Color.textAccent)

                VStack(alignment: .leading, spacing: Layout.guideSpacing) {
                    ForEach(RoomMode.allCases, id: \.self) { mode in
                        HStack(alignment: .firstTextBaseline, spacing: Layout.guideTextSpacing) {
                            Text(mode.title)
                                .font(Font.Pretendard.headline)
                                .foregroundStyle(Color.textPrimary)
                                .fixedSize(horizontal: true, vertical: false)

                            Text(mode.guideDescription)
                                .font(Font.Pretendard.bodySmall)
                                .foregroundStyle(Color.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .layoutPriority(1)
                        }
                    }
                }
            }
            .padding(Layout.padding)
            .frame(width: Layout.width, height: Layout.height, alignment: .leading)
            .background(
                Color.surfaceCanvas,
                in: .rect(cornerRadius: Layout.cornerRadius)
            )
        }
        .fixedSize()
        .shadow(color: Color.black.opacity(0.12), radius: 12, y: 4)
        .accessibilityElement(children: .combine)
    }
}

private struct ModeGuideArrow: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

private extension RoomModeGuideView {
    enum Layout {
        static let width: CGFloat = 356
        static let height: CGFloat = 145
        static let padding: CGFloat = 16
        static let cornerRadius: CGFloat = 16
        static let arrowWidth: CGFloat = 12
        static let arrowHeight: CGFloat = 24
        static let contentSpacing: CGFloat = 16
        static let titleSpacing: CGFloat = 8
        static let titleIconSize: CGFloat = 20
        static let guideSpacing: CGFloat = 8
        static let guideTextSpacing: CGFloat = 12
    }
}

#Preview("Default") {
    NavigationStack {
        RoomCreationView(
            viewModel: RoomCreationViewModel(userID: AppUser.mock.id, services: .mock),
            coverAssetNames: Book.mockCoverAssetNames,
            onProceed: { _, _, _ in }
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
            onProceed: { _, _, _ in }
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
            onProceed: { _, _, _ in }
        )
    }
}
