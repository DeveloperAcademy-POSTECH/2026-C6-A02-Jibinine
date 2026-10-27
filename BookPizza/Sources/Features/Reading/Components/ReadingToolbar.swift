import SwiftUI

/// 책 정보와 도구 버튼을 표시한다. 버튼을 눌렀을 때의 실제 작업은 ReadingView에 전달한다.
struct ReadingToolbar: ToolbarContent {
    let title: String
    let totalPageCount: Int
    let availableWidth: CGFloat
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
    let onRead: () -> Void
    let onDiscussion: () -> Void
    let onToggleAnnotations: () -> Void

    private enum Metrics {
        static let button: CGFloat = 50
        static let icon: CGFloat = 24
        static let toolsWidth: CGFloat = 476
        static let titleCharacterLimit = 10
    }

    private var displayedTitle: String {
        title.count > Metrics.titleCharacterLimit
            ? String(title.prefix(Metrics.titleCharacterLimit)) + "…" : title
    }

    // 한글 10자와 말줄임표가 들어갈 폭을 확보해 내비게이션 바가 제목을 먼저 줄이지 않게 한다.
    private var titleWidth: CGFloat {
        max(80, min(176, availableWidth - 64 - Metrics.toolsWidth - 24 - 66))
    }

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button(action: onBack) {
                Image(systemName: "chevron.backward")
            }
            .accessibilityLabel("뒤로")
        }

        titleToolbarItem

        toolItem("draw", label: "펜 필기", selected: isDrawToolSelected,
                 enabled: areAnnotationsVisible, action: onDraw)

        fixedTrailingSpacer

        toolItem("eraser", label: "내 필기 지우개", selected: isEraseToolSelected,
                 enabled: areAnnotationsVisible, action: onErase)

        fixedTrailingSpacer

        toolItem("text", label: "텍스트 메모", selected: isTextToolSelected,
                 enabled: areAnnotationsVisible, action: onText)

        fixedTrailingSpacer

        toolItem("image", label: "사진 메모", selected: isImageToolSelected,
                 enabled: areAnnotationsVisible, action: onImage)

        fixedTrailingSpacer

        toolItem("mic", label: "음성 메모", selected: isAudioToolSelected,
                 enabled: areAnnotationsVisible, action: onAudio)

        fixedTrailingSpacer

        toolItem("touch", label: "읽기 모드, 페이지 넘기기",
                 selected: isReadingToolSelected, action: onRead)

        fixedTrailingSpacer

        toolItem("comment-plus", label: "대화 위치 추가", selected: isDiscussionToolSelected,
                 enabled: areAnnotationsVisible, action: onDiscussion)

        fixedTrailingSpacer

        toolItem(
            areAnnotationsVisible ? "eye-on" : "eye-off",
            label: areAnnotationsVisible ? "필기 숨기기" : "필기 보이기",
            selected: areAnnotationsVisible,
            accessibilityValue: areAnnotationsVisible ? "보임" : "숨김",
            action: onToggleAnnotations
        )
    }

    private var isReadingToolSelected: Bool {
        !isTextToolSelected && !isDrawToolSelected && !isEraseToolSelected
            && !isImageToolSelected && !isAudioToolSelected && !isDiscussionToolSelected
    }

    @ToolbarContentBuilder
    private var titleToolbarItem: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .topBarLeading) {
                titleLabel
            }
            .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .topBarLeading) {
                titleLabel
            }
        }
    }

    @ToolbarContentBuilder
    private var fixedTrailingSpacer: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
        }
    }

    private var titleLabel: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(displayedTitle)
                .font(Font.Pretendard.headline)
                .foregroundStyle(Color.textPrimary)
                .accessibilityLabel(title)
            if totalPageCount > 0 {
                Text("\(totalPageCount)쪽")
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .lineLimit(1)
        .truncationMode(.tail)
        .frame(width: titleWidth, alignment: .leading)
        .layoutPriority(1)
        .accessibilityElement(children: .combine)
    }

    private func toolItem(
        _ asset: String,
        label: String,
        selected: Bool,
        enabled: Bool = true,
        accessibilityValue: String = "",
        action: @escaping () -> Void
    ) -> some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            iconButton(asset, label: label, selected: selected, action: action)
                // 선택 스타일이 바뀌어도 각 도구가 같은 공간을 차지해 위치가 흔들리지 않는다.
                .frame(width: Metrics.button, height: Metrics.button)
                .disabled(!isReady || !enabled)
                .accessibilityValue(accessibilityValue)
        }
    }

    @ViewBuilder
    private func iconButton(_ asset: String, label: String, selected: Bool = false,
                            action: @escaping () -> Void) -> some View {
        if selected {
            toolbarButton(asset, label: label, action: action)
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.circle)
                .tint(Color.iconAccent)
                .foregroundStyle(Color.iconOnAccent)
                .accessibilityAddTraits(.isSelected)
        } else {
            toolbarButton(asset, label: label, action: action)
                .foregroundStyle(Color.iconAccent)
        }
    }

    private func toolbarButton(_ asset: String, label: String,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(asset)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: Metrics.icon, height: Metrics.icon)
                .accessibilityHidden(true)
        }
        .accessibilityLabel(label)
    }
}
