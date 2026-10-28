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

    let markers: [ReadingMemberProgressMarker]
    let side: Side

    var body: some View {
        VStack(spacing: Self.itemSpacing) {
            ForEach(markers, id: \.id) { marker in
                ReadingMemberProgressIndexItem(marker: marker, side: side)
            }
        }
    }
}

private struct ReadingMemberProgressIndexItem: View {
    let marker: ReadingMemberProgressMarker
    let side: ReadingMemberProgressIndexView.Side
    @State private var showsNickname = false

    var body: some View {
        Button {
            showsNickname = true
        } label: {
            Image(marker.character.assetName)
                .renderingMode(.original)
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
                .padding(side == .right ? .trailing : .leading, 10)
                .frame(width: ReadingMemberProgressIndexView.itemWidth,
                       height: ReadingMemberProgressIndexView.itemHeight,
                       alignment: side == .right ? .trailing : .leading)
                .glassEffect(
                    .regular.tint(Color(uiColor: marker.character.participantColor.annotationBackgroundUIColor)).interactive(),
                    in: ReadingMemberProgressIndexShape(side: side)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(marker.nickname)가 읽은 페이지")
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

#if DEBUG
#Preview("멤버 진도 · 인덱스") {
    ZStack {
        Color.white.ignoresSafeArea()
        VStack(alignment: .leading, spacing: 24) {
            Text("읽는 중").font(.headline)
            Text("함께 읽는 책에 서로의 진도가 표시됩니다.\n캐릭터를 눌러 닉네임을 확인해 보세요.")
            Spacer()
            Text("188 / 189").frame(maxWidth: .infinity).foregroundStyle(.secondary)
        }
        .padding(32)
    }
    .overlay(alignment: .topLeading) {
        ReadingMemberProgressIndexView(
            markers: [ReadingMemberProgressMarker(id: "basil", character: .basil, nickname: "바즈ㅇㄹㅇㄹㅇㄹㅇㄹㅇㅇㄹㅇ")],
            side: .left
        ).padding(.top, 80)
    }
    .overlay(alignment: .topTrailing) {
        ReadingMemberProgressIndexView(
            markers: [
                ReadingMemberProgressMarker(id: "tomato", character: .tomato, nickname: "토미"),
                ReadingMemberProgressMarker(id: "pineapple", character: .pineapple, nickname: "파인")
            ],
            side: .right
        ).padding(.top, 80)
    }
}
#endif
