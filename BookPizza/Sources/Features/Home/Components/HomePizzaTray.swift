import SwiftUI

/// 헤더의 박스 본체 안에서 시작해 오른쪽으로 펼쳐지는 완독 피자 목록.
struct HomePizzaTray: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let rooms: [RoomCardDisplayData]
    let isGuest: Bool
    let box: CGRect
    let availableSize: CGSize
    var coverAssetName: (String) -> String? = { _ in nil }
    var onClose: (() -> Void)? = nil
    let onOpenRoom: (String) -> Void

    private var retractionDistance: CGFloat {
        rooms.isEmpty ? 260 : HomeCompletedPizzasView.height(roomCount: rooms.count, diameter: max(44, box.width),
                                                            maximum: max(44, availableSize.width - box.minX))
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let onClose {
                Color.clear.contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.65, dampingFraction: 0.9)) { onClose() }
                    }
                    .accessibilityHidden(true)
            }
            if rooms.isEmpty {
                Text(isGuest ? String(localized: "로그인하고 교환독서를 시작해요.") : String(localized: "아직 함께 구운 피자가 없어요."))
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
        .transition(reduceMotion ? .opacity : .modifier(
            active: HomePizzaTrayRetraction(progress: 0, originX: box.minX, travel: retractionDistance),
            identity: HomePizzaTrayRetraction(progress: 1, originX: box.minX, travel: retractionDistance)))
    }
}

/// 피자 모양을 유지하며 상자 쪽으로 이동시키고, 상자 왼쪽으로 넘어간 부분은 가린다.
private struct HomePizzaTrayRetraction: AnimatableModifier {
    var progress: CGFloat
    let originX: CGFloat
    let travel: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }
    func body(content: Content) -> some View {
        content
            .offset(x: -(1 - progress) * travel)
            .mask { Rectangle().padding(.leading, max(0, originX)) }
            .opacity(min(1, progress * 5))
            .allowsHitTesting(progress > 0.99)
    }
}
