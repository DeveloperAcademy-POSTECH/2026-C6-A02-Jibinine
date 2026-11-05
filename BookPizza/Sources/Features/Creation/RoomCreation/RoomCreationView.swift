//
//  RoomCreationView.swift
//  BookPizza
//

import SwiftUI

/// 방 정보 입력과 교환독서 책 선택 화면
struct RoomCreationView: View {
    private let form: RoomCreationForm

    init(
        viewModel: RoomCreationViewModel,
        coverAssetNames: [Book.ID: String] = [:],
        onBack: @escaping () -> Void = {},
        onProceed: @escaping (String, Book, RoomMode) -> Void
    ) {
        form = RoomCreationForm(
            viewModel: viewModel,
            coverAssetNames: coverAssetNames,
            onBack: onBack,
            onProceed: onProceed
        )
    }

    var body: some View {
        AppLayoutReader { _ in form }
    }
}

private struct RoomCreationForm: View {
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.isDuoDevice) private var isDuoDevice
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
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
            .padding(.horizontal, windowLayout.horizontalPadding)
            .padding(.top, windowLayout.contentTopPadding(iPad: 48))
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            nextButton
        }
        .background(Color.surfaceCanvas.ignoresSafeArea())
        .ignoresSafeArea(.keyboard, edges: windowLayout.usesCompactLayout ? [] : .bottom)
        .overlayPreferenceValue(RoomModeGuideAnchorKey.self) { anchor in
            if windowLayout.usesCompactLayout && isModeGuidePresented, let anchor {
                GeometryReader { geometry in
                    ZStack(alignment: .top) {
                        Button { isModeGuidePresented = false } label: {
                            Color.clear
                                .contentShape(Rectangle())
                                .ignoresSafeArea()
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("모드 안내 닫기")
                        RoomModeGuideView(width: min(356, max(0, geometry.size.width - 40)))
                            .frame(maxWidth: .infinity)
                            .padding(.top, max(8, geometry[anchor].maxY + 8))
                    }
                    .frame(width: geometry.size.width, height: geometry.size.height)
                }
                .accessibilityAddTraits(.isModal)
            }
        }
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
            let layout = (AppLayout.isPhone && !(isDuoDevice && horizontalSizeClass == .regular)) || (!AppLayout.isPhone && windowLayout.isCompact)
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Layout.fieldSpacing))
                : AnyLayout(HStackLayout(alignment: .top, spacing: Layout.fieldSpacing))
            layout {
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
                        .frame(
                            width: Layout.modeInfoIconSize,
                            height: Layout.modeInfoIconSize
                        )
                        .foregroundStyle(Color.iconSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("교환독서 모드 안내")
                .anchorPreference(key: RoomModeGuideAnchorKey.self, value: .bounds) { $0 }
                .overlay(alignment: .top) {
                    if isModeGuidePresented && !windowLayout.usesCompactLayout {
                        RoomModeGuideView()
                            .offset(y: Layout.modeGuideVerticalOffset)
                            .transition(
                                .opacity.combined(
                                    with: .scale(
                                        scale: 0.98,
                                        anchor: .top
                                    )
                                )
                            )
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
                        .frame(
                            width: Layout.modeChevronSize,
                            height: Layout.modeChevronSize
                        )
                        .foregroundStyle(Color.iconSecondary)
                }
                .padding(.horizontal, Layout.controlHorizontalPadding)
                .frame(
                    maxWidth: .infinity,
                    minHeight: Layout.controlHeight
                )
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
                        .frame(
                            maxWidth: .infinity,
                            maxHeight: .infinity
                        )
                        .contentShape(.rect)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .accessibilityLabel("교환독서 모드")
                .accessibilityValue(viewModel.selectedRoomMode.title)
            }
            .frame(
                maxWidth: .infinity,
                minHeight: Layout.controlHeight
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
            .frame(
                maxWidth: .infinity,
                minHeight: Layout.controlHeight
            )
            .background(
                Color.surfaceInput,
                in: .rect(cornerRadius: Layout.controlCornerRadius)
            )
            .accessibilityLabel("방 이름")
        }
    }

    private var nextButton: some View {
        Button("다음") {
            guard let book = viewModel.selectedBook else { return }

            onProceed(
                viewModel.trimmedRoomName,
                book,
                viewModel.selectedRoomMode
            )
        }
        .buttonStyle(.primary)
        .disabled(!viewModel.canProceed)
        .padding(.horizontal, windowLayout.horizontalPadding)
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

// MARK: - Room Creation Layout

private extension RoomCreationForm {
    enum Layout {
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
        static let modeGuideVerticalOffset: CGFloat = modeInfoIconSize + 4
        static let bottomButtonPadding: CGFloat = 12
    }
}

// MARK: - Room Mode Guide

private struct RoomModeGuideView: View {
    @Environment(\.appWindowLayout) private var windowLayout
    var width: CGFloat = 356
    var body: some View {
        VStack(alignment: .leading, spacing: Layout.contentSpacing) {
            HStack(spacing: Layout.titleSpacing) {
                Image("question-mark")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(
                        width: Layout.titleIconSize,
                        height: Layout.titleIconSize
                    )

                Text("교환독서 모드 안내")
                    .font(Font.Pretendard.headline)
            }
            .foregroundStyle(Color.textAccent)

            VStack(alignment: .leading, spacing: Layout.guideSpacing) {
                ForEach(RoomMode.allCases, id: \.self) { mode in
                    HStack(
                        alignment: .firstTextBaseline,
                        spacing: Layout.guideTextSpacing
                    ) {
                        Text(mode.title)
                            .font(Font.Pretendard.headline)
                            .foregroundStyle(Color.textPrimary)
                            .fixedSize(
                                horizontal: true,
                                vertical: false
                            )

                        Text(mode.guideDescription)
                            .font(Font.Pretendard.bodySmall)
                            .foregroundStyle(Color.textPrimary)
                            .lineLimit(windowLayout.usesCompactLayout ? nil : 1)
                            .fixedSize(horizontal: false, vertical: windowLayout.usesCompactLayout)
                            .minimumScaleFactor(0.8)
                            .layoutPriority(1)
                    }
                }
            }
        }
        // 카드 내부 콘텐츠 영역
        .frame(
            width: width - Layout.padding * 2,
            height: windowLayout.usesCompactLayout ? nil : Layout.height - Layout.padding * 2,
            alignment: .center
        )
        // 카드 내부 16pt 패딩
        .padding(Layout.padding)
        // 직사각형 카드 크기 고정
        .frame(
            width: width,
            height: windowLayout.usesCompactLayout ? nil : Layout.height
        )
        // 화살표 영역 별도 확보
        .padding(.top, windowLayout.usesCompactLayout ? 0 : Layout.arrowHeight)
        // 카드와 화살표를 하나의 Shape으로 렌더링
        .background {
            if windowLayout.usesCompactLayout {
                RoundedRectangle(cornerRadius: Layout.cornerRadius)
                    .fill(Color.surfaceEmphasized)
            } else {
                ModeGuideBackground(
                    cornerRadius: Layout.cornerRadius,
                    arrowWidth: Layout.arrowWidth,
                    arrowHeight: Layout.arrowHeight,
                    arrowCornerRadius: Layout.arrowCornerRadius
                )
                .fill(Color.surfaceEmphasized)
            }
        }
        .shadow(
            color: Color.black.opacity(0.12),
            radius: 12,
            y: 4
        )
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Room Mode Guide Background

private struct ModeGuideBackground: Shape {
    let cornerRadius: CGFloat
    let arrowWidth: CGFloat
    let arrowHeight: CGFloat
    let arrowCornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let cardRect = CGRect(
            x: rect.minX,
            y: rect.minY + arrowHeight,
            width: rect.width,
            height: rect.height - arrowHeight
        )

        var path = Path(
            roundedRect: cardRect,
            cornerRadius: cornerRadius
        )

        let centerX = rect.midX

        let top = CGPoint(
            x: centerX,
            y: rect.minY
        )

        let left = CGPoint(
            x: centerX - arrowWidth / 2,
            y: cardRect.minY
        )

        let right = CGPoint(
            x: centerX + arrowWidth / 2,
            y: cardRect.minY
        )

        // 화살표 상단 꼭짓점에 3pt 곡률 적용
        path.move(to: left)

        path.addArc(
            tangent1End: top,
            tangent2End: right,
            radius: arrowCornerRadius
        )

        path.addLine(to: right)
        path.closeSubpath()

        return path
    }
}

// MARK: - Room Mode Guide Layout

private extension RoomModeGuideView {
    enum Layout {
        // 직사각형 카드 크기
        static let width: CGFloat = 356
        static let height: CGFloat = 145

        // 카드 내부 여백 및 모서리
        static let padding: CGFloat = 16
        static let cornerRadius: CGFloat = 16

        // 화살표 크기 및 모서리 반경
        static let arrowWidth: CGFloat = 18
        static let arrowHeight: CGFloat = 16
        static let arrowCornerRadius: CGFloat = 3

        // 콘텐츠 간격
        static let contentSpacing: CGFloat = 16
        static let titleSpacing: CGFloat = 8
        static let titleIconSize: CGFloat = 20
        static let guideSpacing: CGFloat = 8
        static let guideTextSpacing: CGFloat = 12
    }
}

// MARK: - Previews

#Preview("Default") {
    NavigationStack {
        RoomCreationView(
            viewModel: RoomCreationViewModel(
                userID: AppUser.mock.id,
                services: .mock
            ),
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

private struct RoomModeGuideAnchorKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}
