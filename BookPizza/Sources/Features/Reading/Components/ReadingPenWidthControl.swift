//
//  ReadingPenWidthControl.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/28/26.
//

import SwiftUI

struct ReadingPenWidthControl: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Binding var width: Double
    let color: Color

    static let preferredWidth: CGFloat = 204
    static let height: CGFloat = 50

    var body: some View {
        Slider(value: $width, in: ReadingPenSettings.widthRange) {
            Text("펜 굵기")
        } minimumValueLabel: {
            Circle()
                .fill(color)
                .frame(width: 4, height: 4)
        } maximumValueLabel: {
            Circle()
                .fill(color)
                .frame(width: 12, height: 12)
        }
        .accessibilityLabel(voiceOver("reading.penWidth.label", "펜 굵기"))
        .padding(.horizontal, 20)
        .frame(height: Self.height)
        .platformGlassEffect(in: Capsule())
    }
}

nonisolated struct ReadingPenWidthAnchorKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

#Preview {
    @Previewable @State var width = 1.0

    ReadingPenWidthControl(
        width: $width,
        color: Color(ParticipantColor.color1.annotationUIColor)
    )
    .frame(width: ReadingPenWidthControl.preferredWidth)
    .padding(32)
}
