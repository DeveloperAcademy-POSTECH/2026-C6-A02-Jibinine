import SwiftUI

/// 텍스트 도구를 다시 눌렀을 때 표시하는 글자 크기 조절 패널.
struct ReadingTextSizeControl: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Binding var size: Double
    let color: Color

    static let preferredWidth = ReadingPenWidthControl.preferredWidth
    static let height = ReadingPenWidthControl.height

    var body: some View {
        Slider(value: $size, in: Annotation.textFontSizeRange) {
            Text("글자 크기")
        } minimumValueLabel: {
            Text("Aa").font(.system(size: 12)).foregroundStyle(color)
                .lineLimit(1).fixedSize()
                .accessibilityHidden(true)
        } maximumValueLabel: {
            Text("Aa").font(.system(size: 22)).foregroundStyle(color)
                .lineLimit(1).fixedSize()
                .accessibilityHidden(true)
        }
        .tint(Color.iconAccent)
        .accessibilityLabel(voiceOver("reading.textSize.label", "글자 크기"))
        .accessibilityValue(voiceOver("reading.textSize.value", "\(Int(size))포인트"))
        .padding(.horizontal, 20)
        .frame(height: Self.height)
        .platformGlassEffect(in: Capsule())
    }
}

nonisolated struct ReadingTextSizeAnchorKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}
