import SwiftUI

/// 현재 펼침에서 한 내 작업만 되돌린다. 대화의 장에는 적용하지 않는다.
struct ReadingHistoryControls: View {
    let canUndo: Bool
    let canRedo: Bool
    let onUndo: () -> Void
    let onRedo: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            historyButton("undo", label: "실행 취소", enabled: canUndo, action: onUndo)
            historyButton("redo", label: "다시 실행", enabled: canRedo, action: onRedo)
        }
        .padding(.horizontal, 6)
        .frame(height: 50)
        .modifier(HistoryGlassStyle())
    }

    private func historyButton(_ asset: String, label: String, enabled: Bool,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(asset).renderingMode(.template).resizable().scaledToFit()
                .frame(width: 20, height: 20)
                .frame(width: 36, height: 50)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.iconAccent)
        .disabled(!enabled).opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(label)
    }
}

private struct HistoryGlassStyle: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular.tint(Color.iconOnAccent).interactive(), in: Capsule())
        } else {
            content.background(.regularMaterial, in: Capsule())
        }
    }
}
