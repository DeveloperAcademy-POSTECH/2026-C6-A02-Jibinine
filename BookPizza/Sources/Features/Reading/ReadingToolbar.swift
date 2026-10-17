import SwiftUI

/// Figma: 교환독서 리더 / iPad Landscape / Default의 상단 바.
/// 시스템 navigation toolbar와 기존 벡터 아이콘/semantic token을 사용한다.
struct ReadingToolbar: ToolbarContent {
    let title: String
    let pageStatus: String
    let availableWidth: CGFloat
    let isReady: Bool
    let isTextToolSelected: Bool
    let onBack: () -> Void
    let onText: () -> Void
    let onRead: () -> Void

    private enum Metrics {
        static let button: CGFloat = 50
        static let icon: CGFloat = 24
        static let buttonGap: CGFloat = 4
        static let groupGap: CGFloat = 28
        static let toolsWidth: CGFloat = 476
    }

    private var titleMaxWidth: CGFloat {
        // 세로에서도 8개 도구의 터치 영역을 줄이지 않고, 긴 제목만 말줄임한다.
        max(80, min(260, availableWidth - 64 - Metrics.toolsWidth - 24 - 66))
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
                    Text(title)
                        .font(Font.Pretendard.headline)
                        .foregroundStyle(Color.textPrimary)
                    if !pageStatus.isEmpty {
                        Text(pageStatus)
                            .font(Font.Pretendard.caption)
                            .foregroundStyle(Color.textSecondary)
                            .monospacedDigit()
                    }
                }
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: titleMaxWidth, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
            .padding(.leading, 16)
        }
        .sharedBackgroundVisibility(.hidden)

        ToolbarItem(placement: .topBarTrailing) {
            HStack(spacing: Metrics.groupGap) {
                HStack(spacing: Metrics.buttonGap) {
                    iconButton("text", label: "텍스트 메모", selected: isTextToolSelected, action: onText)
                    // TODO: 각 도구의 실제 기능 구현 후 활성화한다.
                    iconButton("draw", label: "펜 필기", action: {}).disabled(true)
                    iconButton("image", label: "사진 메모", action: {}).disabled(true)
                    iconButton("mic", label: "음성 메모", action: {}).disabled(true)
                    iconButton("emoji", label: "이모지", action: {}).disabled(true)
                }

                HStack(spacing: Metrics.buttonGap) {
                    iconButton("touch", label: "읽기 모드, 페이지 넘기기",
                               selected: !isTextToolSelected, action: onRead)
                    // TODO: 대화 기능 구현 후 활성화한다. 편집 상태와 관계없이 같은 아이콘을 유지한다.
                    iconButton("comment-plus", label: "대화", action: {}).disabled(true)
                }

                // TODO: 다른 참여자의 필기 보이기/숨기기 기능 구현 후 활성화한다.
                iconButton("eye-on", label: "필기 보기", action: {}).disabled(true)
            }
            .fixedSize(horizontal: true, vertical: false)
            .disabled(!isReady)
            .padding(.trailing, 16)
        }
        .sharedBackgroundVisibility(.hidden)
    }

    private func iconButton(_ asset: String, label: String, selected: Bool = false,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(asset)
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

/// 선택/누름 상태는 유리 tint 없이 불투명한 accent 색으로 통일한다.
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
