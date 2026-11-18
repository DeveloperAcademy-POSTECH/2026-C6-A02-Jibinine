import SwiftUI
import UIKit

/// 읽기 화면 위쪽 버튼 줄의 여백
/// - iPhone: 기존 그대로 (좌우 16, 위 6)
/// - iPad: 다른 화면의 상단 줄(뒤로가기·설정)과 같은 자리
///   좌우는 본문 여백(넓은 창 32), 위는 버튼(50) 가운데가 상단 줄(상태 막대 아래 12 + 44 줄)의 가운데에 오도록
enum ReadingHeaderMetrics {
    static func horizontalPadding(width: CGFloat) -> CGFloat {
        AppLayout.isPhone ? 16 : AppWindowLayout(width: width).horizontalPadding
    }

    static var topPadding: CGFloat {
        AppLayout.isPhone ? 6 : NavigationHeaderMetrics.topSpacing + (TabHeaderMetrics.touchSize - 50) / 2
    }
}

/// 책 정보와 도구 버튼을 표시한다. 버튼을 눌렀을 때의 실제 작업은 ReadingView에 전달한다.
struct ReadingToolbar: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// 읽기 화면 위에 떠 있는 바라서 글자 크기에 상한을 둔다 (ReadingView에서 .dynamicTypeSize(...maximumDynamicTypeSize))
    /// - 접근성 크기까지 키우면 바가 본문을 크게 가리고, 도구 버튼이 바 높이를 넘어 본문 아래로 잘린다
    static let maximumDynamicTypeSize: DynamicTypeSize = .xxxLarge

    /// 버튼·아이콘·바 높이 배율: 글자 크기를 따라 커진다 (상한 xxxLarge에서 약 1.35배)
    /// - 오른쪽 세로 도구 열(.trailing)은 폭(56)이 고정이라 그대로 둔다
    private var scale: CGFloat { layout == .trailing ? 1 : dynamicTypeSize.bodyScale }
    private var buttonSize: CGFloat { Metrics.button * scale }
    private var toolButtonSize: CGFloat { Metrics.toolButton * scale }
    private var iconSize: CGFloat { Metrics.icon * scale }
    private var toolIconSize: CGFloat { Metrics.toolIcon * scale }
    enum Layout {
        case top, headerOnly, trailing
    }

    let title: String
    var roomMode: RoomMode? = .basic
    let currentPageLabel: String
    let totalPageCount: Int
    let isReady: Bool
    let areAnnotationsVisible: Bool
    let isTextToolSelected: Bool
    let isDrawToolSelected: Bool
    let isEraseToolSelected: Bool
    let isImageToolSelected: Bool
    let isAudioToolSelected: Bool
    let isDiscussionToolSelected: Bool
    let onBack: () -> Void
    let onText: () -> Void
    let onDraw: () -> Void
    let onErase: () -> Void
    let onImage: () -> Void
    let onAudio: () -> Void
    let onDiscussion: () -> Void
    let onToggleAnnotations: () -> Void
    var activeReaders: [ReadingActiveReader] = []
    var selectedActiveReaderID: String? = nil
    var onSelectActiveReader: (String) -> Void = { _ in }
    var layout: Layout = .top
    var canUndo = false
    var canRedo = false
    var onUndo: () -> Void = {}
    var onRedo: () -> Void = {}

    private enum Metrics {
        static let button: CGFloat = 50
        static let toolButton: CGFloat = 36
        static let icon: CGFloat = 24
        static let toolIcon: CGFloat = 20
        static let buttonGap: CGFloat = 10
        static let groupGap: CGFloat = 20
        static let titleCharacterLimit = 20
    }

    private var displayedTitle: String {
        title.count > Metrics.titleCharacterLimit
            ? String(title.prefix(Metrics.titleCharacterLimit)) + "…" : title
    }

    private var pageProgressText: String {
        String(localized: "\(currentPageLabel) / \(totalPageCount)쪽")
    }

    // 제목과 페이지 표시 중 더 긴 쪽의 폭을 확보한다. 공간이 모자라면 도구를 더보기 메뉴로 접는다.
    private var preferredTitleWidth: CGFloat {
        // 글자 크기 설정만큼 키운 폰트로 재야 큰 글자에서 제목이 "곧,…"처럼 잘리지 않는다
        let textScale = dynamicTypeSize.bodyScale
        let font = UIFont(name: "Pretendard-SemiBold", size: 16 * textScale)
            ?? UIFont.systemFont(ofSize: 16 * textScale, weight: .semibold)
        let titleWidth = (displayedTitle as NSString).size(withAttributes: [.font: font]).width
        let captionFont = UIFont(name: "Pretendard-Regular", size: 14 * textScale)
            ?? UIFont.systemFont(ofSize: 14 * textScale)
        let pageWidth = totalPageCount > 0
            ? (pageProgressText as NSString).size(withAttributes: [.font: captionFont]).width : 0
        return max(80 * textScale, ceil(max(titleWidth, pageWidth)))
    }

    @ViewBuilder
    var body: some View {
        if layout == .trailing {
            trailingTools
        } else {
            topBar
        }
    }

    private var topBar: some View {
        GeometryReader { geometry in
            let horizontalPadding = ReadingHeaderMetrics.horizontalPadding(width: geometry.size.width)
            Group {
                if layout == .headerOnly {
                    let readersWidth = activeReaders.isEmpty ? 0 : min(
                        ReadingActiveReadersView.width(for: activeReaders.count), max(42, geometry.size.width / 3 - 56)
                    )
                    HStack(spacing: 16) {
                        bookInfo(titleWidth: max(0, min(preferredTitleWidth,
                            geometry.size.width - horizontalPadding * 2 - buttonSize - 16 - 32 - 44 * scale - readersWidth
                                - (activeReaders.isEmpty ? 0 : 12))))
                        Spacer(minLength: 0)
                        HStack(spacing: 12) {
                            if !activeReaders.isEmpty {
                                ScrollView(.horizontal) { activeReadersView }
                                    .scrollIndicators(.hidden)
                                    .frame(width: readersWidth, height: 42)
                            }
                            annotationVisibilityButton(usesCompactSize: true)
                                .disabled(!isReady)
                        }
                    }
                } else {
                    horizontalToolbar(availableWidth: geometry.size.width)
                }
            }
            .padding(.horizontal, horizontalPadding)
        }
        // 기본 크기에서는 50, 글자를 키우면 제목·쪽수 두 줄이 들어가도록 같이 커진다
        .frame(height: buttonSize)
    }

    private func horizontalToolbar(availableWidth: CGFloat) -> some View {
        ViewThatFits(in: .horizontal) {
            // 실제로 배정된 너비에 도구가 모두 들어갈 때만 전체 버튼을 표시한다.
            HStack(spacing: 24) {
                bookInfo(titleWidth: preferredTitleWidth)
                Spacer(minLength: 0)
                HStack(spacing: 20) {
                    if !activeReaders.isEmpty { activeReadersView }
                    tools
                }
            }
            HStack(spacing: 16) {
                bookInfo(titleWidth: max(0, min(preferredTitleWidth, availableWidth - 164 * scale
                    - min(ReadingActiveReadersView.width(for: activeReaders.count), max(42, availableWidth - 196))
                    - (activeReaders.isEmpty ? 0 : 16))))
                Spacer(minLength: 0)
                if !activeReaders.isEmpty {
                    // 아주 좁은 창에서도 도구 메뉴를 밀어내지 않고 모든 참여자를 확인할 수 있다.
                    ScrollView(.horizontal) { activeReadersView }
                        .scrollIndicators(.hidden)
                        .frame(width: min(ReadingActiveReadersView.width(for: activeReaders.count),
                                          max(42, availableWidth - 196)), height: 42)
                }
                toolsMenu
            }
        }
    }

    /// 화면 높이가 부족할 때는 스크롤해 모든 도구를 사용할 수 있다.
    private var trailingTools: some View {
        VStack(spacing: 12) {
            ViewThatFits(in: .vertical) {
                verticalToolButtons
                    .fixedSize(horizontal: false, vertical: true)
                ScrollView(.vertical) {
                    verticalToolButtons
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
            }
            .padding(.vertical, 6)
            .frame(width: 56)
            .platformGlassEffect(interactive: true, in: .capsule)
            if isDrawToolSelected || isEraseToolSelected {
                // 자주 쓰는 실행 취소/다시 실행은 도구 목록을 스크롤해도 고정한다.
                ReadingHistoryControls(canUndo: canUndo, canRedo: canRedo, onUndo: onUndo, onRedo: onRedo,
                                       axis: .vertical, usesGlassBackground: false)
                    // 실시간 현황 말풍선이 열려 있을 때는 실행 취소가 같이 눌리지 않게 한다
                    .allowsHitTesting(selectedActiveReaderID == nil)
                    .frame(width: 56)
                    .platformGlassEffect(in: .capsule)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(voiceOver("reading.toolbar.history", "실행 취소와 다시 실행"))
            }
        }
        .frame(width: 56)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(voiceOver("reading.toolbar.tools", "읽기 도구"))
    }

    private var verticalToolButtons: some View {
        VStack(spacing: 0) {
            toolButtons
                .disabled(!isReady)
        }
        .frame(width: 56)
    }

    private var activeReadersView: some View {
        ReadingActiveReadersView(readers: activeReaders, selectedID: selectedActiveReaderID,
                                 onSelect: onSelectActiveReader)
    }

    private func bookInfo(titleWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 16) {
                Button(action: onBack) {
                    Image(systemName: "chevron.backward")
                        .font(.system(size: 20 * scale, weight: .medium))
                }
                .buttonStyle(ReadingToolbarButtonStyle(diameter: buttonSize, iconColor: .iconPrimary))
                .accessibilityLabel(voiceOver("reading.toolbar.back", "뒤로"))
                .accessibilityRemoveTraits(.isButton)

                VStack(alignment: .leading, spacing: 4) {
                    Text(displayedTitle)
                        .font(Font.Pretendard.headline)
                        .foregroundStyle(Color.textPrimary)
                        .accessibilityLabel(title)
                    if totalPageCount > 0 {
                        Text(pageProgressText)
                            .font(Font.Pretendard.caption)
                            .foregroundStyle(Color.textSecondary)
                            .fixedSize(horizontal: true, vertical: false)
                            .accessibilityLabel(voiceOver("reading.toolbar.pageProgress", "\(currentPageLabel) / \(totalPageCount)쪽"))
                    }
                }
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: titleWidth, alignment: .leading)
                .layoutPriority(1)
                .accessibilityElement(children: .combine)
            }
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    private var tools: some View {
        HStack(spacing: Metrics.groupGap) {
            HStack(spacing: Metrics.buttonGap) {
                toolButtons
            }
            .modifier(ReadingToolbarGroupStyle())

            annotationVisibilityButton()
        }
        .fixedSize(horizontal: true, vertical: false)
        .disabled(!isReady)
    }

    @ViewBuilder
    private var toolButtons: some View {
        Group {
            if roomMode == .basic {
                iconButton("draw", label: voiceOver("reading.tool.pen", "펜 필기"), selected: isDrawToolSelected,
                           usesCompactSize: true, usesIndividualGlass: false, action: onDraw)
                    .accessibilityHint(drawingInteractionHint)
                    .anchorPreference(key: ReadingPenWidthAnchorKey.self, value: .bounds) { $0 }
                iconButton("eraser", label: voiceOver("reading.tool.eraser", "내 필기 지우개"), selected: isEraseToolSelected,
                           usesCompactSize: true, usesIndividualGlass: false, action: onErase)
                    .accessibilityHint(drawingInteractionHint)
                iconButton("text", label: voiceOver("reading.tool.text", "텍스트 메모"), selected: isTextToolSelected,
                           usesCompactSize: true, usesIndividualGlass: false, action: onText)
                    .anchorPreference(key: ReadingTextSizeAnchorKey.self, value: .bounds) { $0 }
            }
            if roomMode == .basic || roomMode == .image {
                iconButton("image", label: voiceOver("reading.tool.image", "사진 메모"), selected: isImageToolSelected,
                           usesCompactSize: true, usesIndividualGlass: false, action: onImage)
            }
            if roomMode == .basic || roomMode == .voice {
                iconButton("mic", label: voiceOver("reading.tool.audio", "음성 메모"), selected: isAudioToolSelected,
                           usesCompactSize: true, usesIndividualGlass: false, action: onAudio)
            }
        }
        .disabled(!areAnnotationsVisible)

        iconButton("comment-plus", label: voiceOver("reading.tool.discussionPosition", "대화 위치 추가"), selected: isDiscussionToolSelected,
                   usesCompactSize: true, usesIndividualGlass: false, action: onDiscussion)
            .disabled(!areAnnotationsVisible)
    }

    private func annotationVisibilityButton(usesCompactSize: Bool = false,
                                            usesIndividualGlass: Bool = true) -> some View {
        iconButton(areAnnotationsVisible ? "eye-on" : "eye-off",
                   label: areAnnotationsVisible ? voiceOver("reading.tool.showAnnotations", "필기 보이기") : voiceOver("reading.tool.hideAnnotations", "필기 숨기기"),
                   selected: areAnnotationsVisible, usesCompactSize: usesCompactSize,
                   usesIndividualGlass: usesIndividualGlass, action: onToggleAnnotations)
    }

    private var drawingInteractionHint: String {
        if AppLayout.isPhone {
            voiceOver("reading.placement.drawing", "필기·지우개 사용 중에는 화면 아래의 페이지 이동 버튼으로 넘겨주세요.")
        } else {
            voiceOver("reading.tool.drawingInteraction.hint", "Apple Pencil로 필기하거나 지우고, 손가락으로 기록을 선택하거나 페이지를 넘길 수 있습니다.")
        }
    }

    private var toolsMenu: some View {
        Menu {
            Group {
                if roomMode == .basic {
                    menuButton("draw", label: isDrawToolSelected ? String(localized: "펜 굵기 조절") : String(localized: "펜 필기"),
                               spokenLabel: isDrawToolSelected ? voiceOver("reading.tool.penWidth", "펜 굵기 조절") : voiceOver("reading.tool.pen", "펜 필기"),
                               selected: isDrawToolSelected, action: onDraw)
                        .accessibilityHint(drawingInteractionHint)
                    menuButton("eraser", label: String(localized: "내 필기 지우개"), spokenLabel: voiceOver("reading.tool.eraser", "내 필기 지우개"), selected: isEraseToolSelected, action: onErase)
                        .accessibilityHint(drawingInteractionHint)
                    menuButton("text", label: isTextToolSelected ? String(localized: "글자 크기 조절") : String(localized: "텍스트 메모"),
                               spokenLabel: isTextToolSelected ? voiceOver("reading.tool.textSize", "글자 크기 조절") : voiceOver("reading.tool.text", "텍스트 메모"),
                               selected: isTextToolSelected, action: onText)
                }
                if roomMode == .basic || roomMode == .image {
                    menuButton("image", label: String(localized: "사진 메모"), spokenLabel: voiceOver("reading.tool.image", "사진 메모"), selected: isImageToolSelected, action: onImage)
                }
                if roomMode == .basic || roomMode == .voice {
                    menuButton("mic", label: String(localized: "음성 메모"), spokenLabel: voiceOver("reading.tool.audio", "음성 메모"), selected: isAudioToolSelected, action: onAudio)
                }
            }
            .disabled(!areAnnotationsVisible)
            Divider()
            menuButton("comment-plus", label: String(localized: "대화의 장 추가"), spokenLabel: voiceOver("reading.tool.discussion", "대화의 장 추가"), selected: isDiscussionToolSelected,
                       action: onDiscussion)
                .disabled(!areAnnotationsVisible)
            menuButton(areAnnotationsVisible ? "eye-on" : "eye-off",
                       label: areAnnotationsVisible ? String(localized: "필기 보이기") : String(localized: "필기 숨기기"),
                       spokenLabel: areAnnotationsVisible ? voiceOver("reading.tool.showAnnotations", "필기 보이기") : voiceOver("reading.tool.hideAnnotations", "필기 숨기기"),
                       selected: false, action: onToggleAnnotations)
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: iconSize, weight: .medium))
        }
        .buttonStyle(ReadingToolbarButtonStyle(diameter: buttonSize))
        // 좁은 창에서는 펜 대신 더보기 버튼 아래에 굵기 조절 패널을 배치한다.
        .anchorPreference(key: ReadingPenWidthAnchorKey.self, value: .bounds) { $0 }
        .anchorPreference(key: ReadingTextSizeAnchorKey.self, value: .bounds) { $0 }
        .disabled(!isReady)
        .accessibilityLabel(voiceOver("reading.toolbar.more", "읽기 도구 더보기"))
        .accessibilityRemoveTraits(.isButton)
    }

    private func menuButton(_ asset: String, label: String, spokenLabel: String, selected: Bool,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label {
                Text(selected ? "\(label) ✓" : label)
                    .accessibilityLabel(Text(verbatim: spokenLabel))
            } icon: {
                Image(asset).renderingMode(.template)
            }
        }
        .accessibilityLabel(spokenLabel)
        .accessibilityRemoveTraits(.isButton)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func iconButton(_ asset: String, label: String, selected: Bool = false,
                            systemImage: Bool = false,
                            usesCompactSize: Bool = false,
                            usesIndividualGlass: Bool = true,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            (systemImage ? Image(systemName: asset) : Image(asset))
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(
                    width: usesCompactSize ? toolIconSize : iconSize,
                    height: usesCompactSize ? toolIconSize : iconSize
                )
                .accessibilityHidden(true)
        }
        .buttonStyle(ReadingToolbarButtonStyle(
            diameter: usesCompactSize ? (layout == .top ? toolButtonSize : 44 * scale) : buttonSize,
            isSelected: selected,
            usesGlassBackground: usesIndividualGlass
        ))
        .accessibilityLabel(label)
        .accessibilityRemoveTraits(.isButton)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// 선택됐거나 누르는 중에는 accent 배경과 onAccent 아이콘으로 통일한다.
private struct ReadingToolbarButtonStyle: ButtonStyle {
    let diameter: CGFloat
    var isSelected = false
    var usesGlassBackground = true
    var iconColor: Color = .iconAccent

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        Group {
            if #available(iOS 26.0, *), usesGlassBackground {
                configuration.label
                    .foregroundStyle(
                        isSelected ? Color.iconOnAccent : iconColor
                    )
                    .frame(width: diameter, height: diameter)
                    .glassEffect(
                        isSelected
                            ? .regular.tint(Color.iconAccent).interactive()
                            : .regular.interactive(),
                        in: Circle()
                    )
            } else if isSelected || configuration.isPressed {
                configuration.label
                    .foregroundStyle(Color.iconOnAccent)
                    .frame(width: diameter, height: diameter)
                    .background(Color.iconAccent, in: Circle())
            } else {
                // iPadOS 18에서는 비선택 도구에 별도 배경을 두지 않는다.
                configuration.label
                    .foregroundStyle(iconColor)
                    .frame(width: diameter, height: diameter)
            }
        }
        .contentShape(Circle())
        .opacity(isEnabled ? 1 : 0.4)
    }
}

/// iPadOS 26 이상에서는 읽기 도구를 하나의 Glass 캡슐로 묶는다.
private struct ReadingToolbarGroupStyle: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .padding(.horizontal, 6)
                .padding(.vertical, 7)
                .glassEffect(.regular.interactive(), in: Capsule())
        } else {
            content
        }
    }
}
