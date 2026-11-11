import SwiftUI

struct ReadingMemberProgressMarker: Equatable {
    let id: String
    let character: RoomCardCharacter
    let nickname: String
}

/// 현재 펼쳐진 페이지의 멤버를 책 바깥쪽 인덱스로 표시한다.
struct ReadingMemberProgressIndexView: View {
    enum Side { case left, right }
    static let itemWidth: CGFloat = 70
    static let itemHeight: CGFloat = 40
    static let itemSpacing: CGFloat = 8
    static let iconSize: CGFloat = 24
    static let minimumHitSide: CGFloat = 44

    let markers: [ReadingMemberProgressMarker]
    let side: Side
    /// 페이지 표시 배율. 음성 메모처럼 페이지가 작게 보이면 책갈피도 함께 줄인다 (1 이상은 기존 크기 유지)
    var scale: CGFloat = 1

    /// 보이는 책갈피 크기
    static func visualSize(scale: CGFloat) -> CGSize {
        let scale = min(max(scale, 0.01), 1)
        return CGSize(width: itemWidth * scale, height: itemHeight * scale)
    }

    /// 책갈피 한 줄이 차지하는 영역. 보이는 크기가 줄어도 누르는 영역은 44pt 이상으로 둔다.
    static func rowSize(scale: CGFloat) -> CGSize {
        let visual = visualSize(scale: scale)
        let spacing = itemSpacing * min(max(scale, 0.01), 1)
        return CGSize(width: max(visual.width, minimumHitSide),
                      height: max(visual.height + spacing, minimumHitSide))
    }

    /// 책갈피 전체 영역 크기 (마지막 줄 아래 간격은 빼지 않는다)
    static func size(count: Int, scale: CGFloat) -> CGSize {
        let row = rowSize(scale: scale)
        return CGSize(width: row.width, height: row.height * CGFloat(count))
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(markers, id: \.id) { marker in
                ReadingMemberProgressIndexItem(marker: marker, side: side, scale: scale)
            }
        }
    }
}

private struct ReadingMemberProgressIndexItem: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    let marker: ReadingMemberProgressMarker
    let side: ReadingMemberProgressIndexView.Side
    var scale: CGFloat = 1
    @State private var showsNickname = false

    var body: some View {
        let visual = ReadingMemberProgressIndexView.visualSize(scale: scale)
        let row = ReadingMemberProgressIndexView.rowSize(scale: scale)
        let iconScale = visual.height / ReadingMemberProgressIndexView.itemHeight
        let edge: Alignment = side == .right ? .trailing : .leading
        Button {
            showsNickname = true
        } label: {
            Image(marker.character.assetName)
                .renderingMode(.original)
                .resizable()
                .scaledToFit()
                .frame(width: ReadingMemberProgressIndexView.iconSize * iconScale,
                       height: ReadingMemberProgressIndexView.iconSize * iconScale)
                .padding(side == .right ? .trailing : .leading, 10 * iconScale)
                .frame(width: visual.width, height: visual.height, alignment: edge)
                .readingProgressIndexBackground(
                    Color(uiColor: marker.character.participantColor.annotationBackgroundUIColor),
                    in: ReadingMemberProgressIndexShape(side: side)
                )
                // 보이는 책갈피는 화면 바깥쪽 끝에 붙이고, 누르는 영역은 줄 전체로 넓힌다.
                .frame(width: row.width, height: row.height, alignment: edge)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(voiceOver("reading.presence.bookmark", "\(marker.nickname)가 읽은 페이지"))
        .popover(isPresented: $showsNickname) {
            Text(marker.nickname)
                .font(.custom("Pretendard-SemiBold", size: 14))
                .foregroundStyle(Color(uiColor: marker.character.participantColor.annotationUIColor))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 10)
                .presentationCompactAdaptation(.popover)
        }
    }
}

private extension View {
    /// iOS 26에서는 Liquid Glass를, iOS 18에서는 같은 색의 반투명 배경을 사용한다.
    @ViewBuilder
    func readingProgressIndexBackground<S: Shape>(_ tint: Color, in shape: S) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular.tint(tint).interactive(), in: shape)
        } else {
            background(tint.opacity(0.2), in: shape)
        }
    }
}

/// 반대쪽 페이지에서는 리본의 파인 끝도 좌우 반전한다.
private struct ReadingMemberProgressIndexShape: Shape {
    let side: ReadingMemberProgressIndexView.Side

    func path(in rect: CGRect) -> Path {
        let notch = min(rect.height * 0.55, rect.width * 0.25)
        let radius = min(3.0, notch / 3)
        // 오른쪽 인덱스는 왼쪽이, 왼쪽 인덱스는 오른쪽이 책 안쪽이다.
        func x(_ value: CGFloat) -> CGFloat {
            side == .right ? rect.minX + value : rect.maxX - value
        }
        var path = Path()
        path.move(to: CGPoint(x: x(radius), y: rect.minY))
        path.addLine(to: CGPoint(x: x(rect.width), y: rect.minY))
        path.addLine(to: CGPoint(x: x(rect.width), y: rect.maxY))
        path.addLine(to: CGPoint(x: x(radius), y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: x(radius * 0.7), y: rect.maxY - radius * 0.7),
                          control: CGPoint(x: x(0), y: rect.maxY))
        path.addLine(to: CGPoint(x: x(notch - radius), y: rect.midY + radius))
        path.addQuadCurve(to: CGPoint(x: x(notch - radius), y: rect.midY - radius),
                          control: CGPoint(x: x(notch), y: rect.midY))
        path.addLine(to: CGPoint(x: x(radius * 0.7), y: rect.minY + radius * 0.7))
        path.addQuadCurve(to: CGPoint(x: x(radius), y: rect.minY),
                          control: CGPoint(x: x(0), y: rect.minY))
        path.closeSubpath()
        return path
    }
}
