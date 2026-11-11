import SwiftUI

/// 현재 펼침에서 한 내 작업만 되돌린다. 대화의 장에는 적용하지 않는다.
struct ReadingHistoryControls: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    let canUndo: Bool
    let canRedo: Bool
    let onUndo: () -> Void
    let onRedo: () -> Void
    var axis: Axis = .horizontal
    var usesGlassBackground = true

    var body: some View {
        let layout = axis == .vertical
            ? AnyLayout(VStackLayout(spacing: 6))
            : AnyLayout(HStackLayout(spacing: 10))
        layout {
            historyButton("undo", label: voiceOver("reading.history.undo", "실행 취소"), enabled: canUndo, action: onUndo)
            historyButton("redo", label: voiceOver("reading.history.redo", "다시 실행"), enabled: canRedo, action: onRedo)
        }
        .padding(.horizontal, usesGlassBackground ? 6 : 0)
        .frame(height: axis == .horizontal ? 50 : nil)
        .modifier(HistoryGlassStyle(isEnabled: usesGlassBackground))
    }

    private func historyButton(_ asset: String, label: String, enabled: Bool,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(asset).renderingMode(.template).resizable().scaledToFit()
                .frame(width: 20, height: 20)
                .frame(width: axis == .vertical ? 44 : 36, height: axis == .vertical ? 44 : 50)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.iconAccent)
        .disabled(!enabled).opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(label)
        .accessibilityRemoveTraits(.isButton)
    }
}

private struct HistoryGlassStyle: ViewModifier {
    var isEnabled = true

    @ViewBuilder
    func body(content: Content) -> some View {
        if !isEnabled {
            content
        } else if #available(iOS 26.0, *) {
            content.glassEffect(.regular.tint(Color.iconOnAccent), in: Capsule())
        } else {
            content.background(.regularMaterial, in: Capsule())
        }
    }
}
