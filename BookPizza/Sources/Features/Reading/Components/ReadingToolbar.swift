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
        static let buttonGap: CGFloat = 4
        static let groupGap: CGFloat = 28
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
            HStack(spacing: 16) {
                Button(action: onBack) {
                    Image(systemName: "chevron.backward")
                        .font(.system(size: 20, weight: .medium))
                }
                .buttonStyle(ReadingToolbarButtonStyle(diameter: Metrics.button, iconColor: .iconPrimary))
                .accessibilityLabel("뒤로")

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
            .fixedSize(horizontal: true, vertical: false)
            .padding(.leading, 16)
        }
        .sharedBackgroundVisibility(.hidden)

        ToolbarItem(placement: .topBarTrailing) {
            HStack(spacing: Metrics.groupGap) {
                HStack(spacing: Metrics.buttonGap) {
                    iconButton("text", label: "텍스트 메모", selected: isTextToolSelected, action: onText)
                    iconButton("draw", label: "펜 필기", selected: isDrawToolSelected, action: onDraw)
                    iconButton("eraser", label: "내 필기 지우개", selected: isEraseToolSelected,
                               systemImage: true, action: onErase)
                    iconButton("image", label: "사진 메모", selected: isImageToolSelected, action: onImage)
                    iconButton("mic", label: "음성 메모", selected: isAudioToolSelected, action: onAudio)
                }
                .disabled(!areAnnotationsVisible)

                HStack(spacing: Metrics.buttonGap) {
                    iconButton("touch", label: "읽기 모드, 페이지 넘기기",
                               selected: !isTextToolSelected && !isDrawToolSelected
                                && !isEraseToolSelected && !isImageToolSelected && !isAudioToolSelected
                                && !isDiscussionToolSelected,
                               action: onRead)
                    iconButton("comment-plus", label: "대화 위치 추가", selected: isDiscussionToolSelected,
                               action: onDiscussion)
                        .disabled(!areAnnotationsVisible)
                }

                iconButton(areAnnotationsVisible ? "eye-on" : "eye-off",
                           label: areAnnotationsVisible ? "필기 숨기기" : "필기 보이기",
                           selected: areAnnotationsVisible, action: onToggleAnnotations)
                    .accessibilityValue(areAnnotationsVisible ? "보임" : "숨김")
            }
            .fixedSize(horizontal: true, vertical: false)
            .disabled(!isReady)
            .padding(.trailing, 16)
        }
        .sharedBackgroundVisibility(.hidden)
    }

    private func iconButton(_ asset: String, label: String, selected: Bool = false,
                            systemImage: Bool = false,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            (systemImage ? Image(systemName: asset) : Image(asset))
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: Metrics.icon, height: Metrics.icon)
                .accessibilityHidden(true)
        }
        .buttonStyle(ReadingToolbarButtonStyle(diameter: Metrics.button, isSelected: selected))
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// 선택됐거나 누르는 중에는 accent 배경과 onAccent 아이콘으로 통일한다.
private struct ReadingToolbarButtonStyle: ButtonStyle {
    let diameter: CGFloat
    var isSelected = false
    var iconColor: Color = .iconAccent
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        Group {
            if isSelected || configuration.isPressed {
                configuration.label
                    .foregroundStyle(Color.iconOnAccent)
                    .frame(width: diameter, height: diameter)
                    .background(Color.iconAccent, in: Circle())
            } else {
                configuration.label
                    .foregroundStyle(iconColor)
                    .frame(width: diameter, height: diameter)
                    .glassEffect(.regular.tint(Color.iconOnAccent).interactive(), in: Circle())
            }
        }
        .contentShape(Circle())
        .opacity(isEnabled ? 1 : 0.4)
    }
}
