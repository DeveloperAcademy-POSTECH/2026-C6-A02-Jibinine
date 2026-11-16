//
//  RoomCreationView.swift
//  BookPizza
//

import SwiftUI

enum RoomCreationRotorStop: CaseIterable {
    case roomName
    case roomMode
    case bookPicker
    case next
}

private extension RoomCreationRotorStop {
    func accessibilityTitle(using voiceOver: VoiceOverLocalization) -> String {
        switch self {
        case .roomName: voiceOver("creation.name", "방 이름")
        case .roomMode: voiceOver("creation.mode.heading", "모드 선택")
        case .bookPicker: voiceOver("creation.books.heading", "책 고르기")
        case .next: voiceOver("creation.next", "다음")
        }
    }
}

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
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.isDuoDevice) private var isDuoDevice
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// 모드 안내(?)·모드 화살표 아이콘 배율: 글자와 같이 커지되 1.5배까지
    @CappedScaledMetric private var iconScale: CGFloat = 1
    @State private var viewModel: RoomCreationViewModel
    /// 입력칸에 보이는 방 이름
    /// - ViewModel에서 바로 자르면 값이 이전과 같아져 입력칸이 다시 그려지지 않고, 넘친 글자가 화면에 남는다
    /// - 그래서 넘친 값을 먼저 받은 뒤(값 변화) 잘린 값으로 한 번 더 바꿔 입력칸을 다시 그린다
    @State private var roomNameInput = ""
    @State private var isModeGuidePresented = false
    @Namespace private var rotorNamespace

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
        // 방 이름 입력 중에도 다음 버튼이 키보드 위로 따라 올라오지 않게 한다
        .keyboardStableBottomBar(spacing: 0) {
            bottomBar
        }
        .accessibilityElement(children: .contain)
        .accessibilityRotor(voiceOver("creation.rotor", "방 만들기 단계")) {
            // 로터 빌더 안에서 if를 쓰면 Optional 타입이 생겨 실행 중 타입 조회에 실패(크래시)한다
            // → 조건은 목록 쪽에 두고, 빌더에는 ForEach 하나만 둔다
            ForEach(isModeGuidePresented ? [] : RoomCreationRotorStop.allCases, id: \.self) { stop in
                AccessibilityRotorEntry(Text(verbatim: stop.accessibilityTitle(using: voiceOver)), id: stop, in: rotorNamespace)
            }
        }
        .background(Color.surfaceCanvas.ignoresSafeArea())
        .ignoresSafeArea(.keyboard, edges: windowLayout.usesCompactLayout ? [] : .bottom)
        .overlayPreferenceValue(RoomModeGuideAnchorKey.self) { anchor in
            if isModeGuidePresented, let anchor {
                GeometryReader { geometry in
                    RoomModeGuideOverlay(anchor: geometry[anchor], containerSize: geometry.size) {
                        isModeGuidePresented = false
                    }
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
                .accessibilityLabel(voiceOver("creation.close", "닫기"))
            }
        }
    }

    private var screenTitle: some View {
        Text("방 만들기")
            .font(Font.Pretendard.display)
            .tracking(-0.56)
            .foregroundStyle(Color.textPrimary)
            .accessibilityAddTraits(.isHeader)
            .accessibilityLabel(voiceOver("creation.title", "방 만들기"))
    }

    private var formContent: some View {
        VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
            // 접근성 글자 크기에서는 방 이름·모드 선택을 나란히 두면 칸이 좁아서 위아래로 쌓는다
            let layout = (AppLayout.isPhone && !(isDuoDevice && horizontalSizeClass == .regular))
                || (!AppLayout.isPhone && windowLayout.isCompact)
                || dynamicTypeSize.isAccessibilitySize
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
                coverAssetNames: coverAssetNames,
                rotorNamespace: rotorNamespace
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
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityLabel(voiceOver("creation.mode.heading", "모드 선택"))
                    .accessibilityRotorEntry(id: RoomCreationRotorStop.roomMode, in: rotorNamespace)

                Button {
                    isModeGuidePresented.toggle()
                } label: {
                    Image("question-mark")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(
                            width: Layout.modeInfoIconSize * iconScale,
                            height: Layout.modeInfoIconSize * iconScale
                        )
                        .foregroundStyle(Color.iconSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(voiceOver("creation.mode.guide", "교환독서 모드 안내"))
                .anchorPreference(key: RoomModeGuideAnchorKey.self, value: .bounds) { $0 }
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
                            width: Layout.modeChevronSize * iconScale,
                            height: Layout.modeChevronSize * iconScale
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
                            Text(verbatim: mode.title)
                                .accessibilityLabel(Text(verbatim: mode.accessibilityTitle(using: voiceOver)))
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
                .accessibilityLabel(voiceOver("creation.mode", "교환독서 모드"))
                .accessibilityValue(viewModel.selectedRoomMode.accessibilityTitle(using: voiceOver))
            }
            .frame(
                maxWidth: .infinity,
                minHeight: Layout.controlHeight
            )
        }
        .accessibilityElement(children: .contain)
    }

    private var roomNameSection: some View {
        VStack(alignment: .leading, spacing: Layout.labelSpacing) {
            Text("방 이름")
                .font(Font.Pretendard.title2)
                .tracking(-0.36)
                .foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityLabel(voiceOver("creation.name", "방 이름"))
                .accessibilityRotorEntry(id: RoomCreationRotorStop.roomName, in: rotorNamespace)

            // placeholder는 화면에만. 대신 글자 수 제한은 VoiceOver 힌트로 읽어 준다
            TextField("", text: $roomNameInput)
            .screenOnlyPlaceholder(
                "최대 \(RoomCreationViewModel.maximumRoomNameLength)자",
                isShown: roomNameInput.isEmpty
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
            .inputErrorBorder(viewModel.isRoomNameOverLimit, cornerRadius: Layout.controlCornerRadius)
            // 안내 문구는 아래 내용과의 간격 안에 띄워서, 문구가 생겨도 모드 선택·책 목록이 밀리지 않게 한다
            .inputErrorMessageOverlay(
                viewModel.isRoomNameOverLimit ? roomNameOverLimitMessage : nil,
                accessibilityText: voiceOver(
                    "creation.name.overLimit",
                    "방 이름은 최대 \(RoomCreationViewModel.maximumRoomNameLength)자까지 작성 가능해요."
                )
            )
            .accessibilityLabel(voiceOver("creation.name", "방 이름"))
            .accessibilityHint(voiceOver("creation.name.limit", "최대 \(RoomCreationViewModel.maximumRoomNameLength)자"))
            .onAppear { roomNameInput = viewModel.roomName }
            .onChange(of: roomNameInput) { _, newValue in
                viewModel.updateRoomName(newValue)
                if newValue != viewModel.roomName { roomNameInput = viewModel.roomName }
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// 선택한 책을 다음 버튼 바로 위에 고정해 목록을 스크롤해도 확인할 수 있게 한다
    private var bottomBar: some View {
        VStack(spacing: Layout.bottomBarSpacing) {
            if viewModel.bookSelectionPolicy == .editable {
                RoomCreationSelectedBookRow(viewModel: viewModel)
            }

            nextButton
        }
        .padding(.horizontal, windowLayout.horizontalPadding)
        .padding(.vertical, Layout.bottomButtonPadding)
        .background(Color.surfaceCanvas)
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
        .accessibilityLabel(voiceOver("creation.next", "다음"))
        .accessibilityValue(nextAccessibilityValue)
        .accessibilityRotorEntry(id: RoomCreationRotorStop.next, in: rotorNamespace)
    }

    private var roomNameOverLimitMessage: String {
        "방 이름은 최대 \(RoomCreationViewModel.maximumRoomNameLength)자까지 작성 가능해요."
    }

    private var nextAccessibilityValue: String {
        var requirements: [String] = []
        if viewModel.trimmedRoomName.isEmpty {
            requirements.append(voiceOver("creation.name.required", "방 이름을 입력해 주세요."))
        }
        if viewModel.selectedBook == nil {
            requirements.append(voiceOver("creation.books.required", "책을 선택해 주세요."))
        }
        return requirements.joined(separator: " ")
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
        static let bottomButtonPadding: CGFloat = 12
        static let bottomBarSpacing: CGFloat = 12
    }
}

// MARK: - Room Mode Guide

private struct RoomModeGuideOverlay: View {
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.voiceOverLocalization) private var voiceOver
    @State private var naturalHeight: CGFloat = 180
    let anchor: CGRect
    let containerSize: CGSize
    let onDismiss: () -> Void

    var body: some View {
        let width = min(356, max(0, containerSize.width - 40))
        let placement = RoomModeGuidePlacement(
            anchor: anchor, container: containerSize,
            preferredSize: CGSize(width: width, height: naturalHeight),
            centersHorizontally: windowLayout.usesCompactLayout
        )

        ZStack(alignment: .topLeading) {
            Button(action: onDismiss) {
                Color.clear.contentShape(Rectangle()).ignoresSafeArea()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(voiceOver("creation.mode.guide.close", "모드 안내 닫기"))

            // 어느 쪽에도 전체 안내가 들어가지 않으면 더 넓은 쪽에서 스크롤한다.
            ScrollView {
                RoomModeGuideView(width: width, opensAbove: placement.opensAbove)
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { naturalHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(width: placement.frame.width, height: placement.frame.height)
            .position(x: placement.frame.midX, y: placement.frame.midY)
        }
        .frame(width: containerSize.width, height: containerSize.height)
        .accessibilityAction(.escape, onDismiss)
    }
}

private struct RoomModeGuideView: View {
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.voiceOverLocalization) private var voiceOver
    var width: CGFloat = 356
    var opensAbove = false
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
                    .accessibilityLabel(voiceOver("creation.mode.guide", "교환독서 모드 안내"))
            }
            .foregroundStyle(Color.textAccent)

            Grid(
                alignment: .leading,
                horizontalSpacing: Layout.guideTextSpacing,
                verticalSpacing: Layout.guideSpacing
            ) {
                ForEach(RoomMode.allCases, id: \.self) { mode in
                    GridRow(alignment: .firstTextBaseline) {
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
                            .multilineTextAlignment(.leading)
                            .lineLimit(windowLayout.usesCompactLayout ? nil : 1)
                            .fixedSize(horizontal: false, vertical: windowLayout.usesCompactLayout)
                            .minimumScaleFactor(0.8)
                            .layoutPriority(1)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(mode.accessibilityGuide(using: voiceOver))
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
        .padding(.top, windowLayout.usesCompactLayout || opensAbove ? 0 : Layout.arrowHeight)
        .padding(.bottom, !windowLayout.usesCompactLayout && opensAbove ? Layout.arrowHeight : 0)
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
                .rotation(.degrees(opensAbove ? 180 : 0))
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

private extension RoomMode {
    func accessibilityTitle(using voiceOver: VoiceOverLocalization) -> String {
        switch self {
        case .basic: voiceOver("creation.mode.basic", "기본모드")
        case .voice: voiceOver("creation.mode.voice", "음성모드")
        case .image: voiceOver("creation.mode.image", "이미지모드")
        }
    }

    func accessibilityGuide(using voiceOver: VoiceOverLocalization) -> String {
        switch self {
        case .basic: voiceOver("room.settings.mode.basic", "기본모드, 글, 필기, 음성, 이미지로 기록할 수 있어요.")
        case .voice: voiceOver("room.settings.mode.voice", "음성모드, 음성메모로만 기록할 수 있어요.")
        case .image: voiceOver("room.settings.mode.image", "이미지모드, 이미지, 사진으로만 기록할 수 있어요.")
        }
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
