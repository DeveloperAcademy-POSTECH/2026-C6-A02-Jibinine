import SwiftUI

/// 헤더의 박스 본체 안에서 시작해 오른쪽으로 펼쳐지는 완독 피자 목록.
struct HomePizzaTray: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let rooms: [RoomCardDisplayData]
    let isGuest: Bool
    let box: CGRect
    let availableSize: CGSize
    var coverAssetName: (String) -> String? = { _ in nil }
    let onClose: () -> Void
    let onOpenRoom: (String) -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.65, dampingFraction: 0.9)) { onClose() }
                }
                .accessibilityHidden(true)
            if rooms.isEmpty {
                Text(isGuest ? "로그인하고 교환독서를 시작해요." : "아직 함께 구운 피자가 없어요.")
                    .font(Font.Pretendard.caption).foregroundStyle(Color.textAccent)
                    .padding(12).background(Color.surfaceEmphasized, in: RoundedRectangle(cornerRadius: 12))
                    .frame(width: min(240, max(0, availableSize.width - box.maxX - 24)))
                    .position(x: box.maxX + 12 + min(240, max(0, availableSize.width - box.maxX - 24)) / 2,
                              y: box.midY)
            } else {
                let diameter = max(44, box.width)
                let start = box.midX - diameter / 2 - 8
                let maximum = max(diameter + 16, availableSize.width - start - 8)
                let width = HomeCompletedPizzasView.height(roomCount: rooms.count, diameter: diameter, maximum: maximum)
                HomeCompletedPizzasView(rooms: rooms, pizzaDiameter: diameter, maximumHeight: diameter,
                                       maximumWidth: maximum, coverAssetName: coverAssetName, onOpenRoom: onOpenRoom)
                    .position(x: start + width / 2, y: box.midY)
            }
        }
        .frame(width: availableSize.width, height: availableSize.height)
        .transition(.identity)
    }
}
