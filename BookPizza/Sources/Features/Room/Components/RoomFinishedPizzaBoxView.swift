import SwiftUI

/// 전원 완독 보상. 상단 경첩을 중심으로 뚜껑이 열리고 방 멤버의 피자가 드러난다.
struct RoomFinishedPizzaBoxView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    let roomId: String
    let toppings: [RoomCardCharacter]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOpen = false
    private let contentScale: CGFloat = 1.35

    var body: some View {
        Button {
            isOpen.toggle()
        } label: {
            GeometryReader { geometry in
                let scale = min(geometry.size.width / 246, geometry.size.height / 304) * contentScale
                ZStack(alignment: .topLeading) {
                    Image("pizza-box-bottom")
                        .resizable().scaledToFit()
                        .frame(width: 246, height: 245)
                        .position(x: 123, y: 167.5)

                    RoomPizzaView(roomId: roomId, toppings: toppings, progress: 1)
                        .frame(width: 190, height: 190)
                        .position(x: 123, y: 167.5)

                    PizzaBoxLid(angle: isOpen ? -100 : 0)
                        .animation(reduceMotion ? nil : .spring(response: 0.65, dampingFraction: 0.9),
                                   value: isOpen)
                        .position(x: 123, y: 173)
                }
                .frame(width: 246, height: 304, alignment: .topLeading)
                .scaleEffect(scale, anchor: .topLeading)
                .position(x: geometry.size.width / 2 + 123 * (1 - scale),
                          y: geometry.size.height / 2 + 152 * (1 - scale))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PizzaBoxButtonStyle())
        .accessibilityLabel(isOpen
            ? voiceOver("room.detail.pizzaBox.close", "완성된 피자, 피자박스 닫기")
            : voiceOver("room.detail.pizzaBox.open", "전원 완독, 피자박스 열기"))
        .accessibilityHint(isOpen
            ? voiceOver("room.detail.pizzaBox.closeHint", "두 번 탭하면 뚜껑을 닫습니다")
            : voiceOver("room.detail.pizzaBox.openHint", "두 번 탭하면 완성된 피자를 보여줍니다"))
    }
}

/// 목표 상태가 아닌 현재 회전 각도로 판별해, 안쪽 면이 보일 때만 에셋을 바꾼다.
struct PizzaBoxLid: View, Animatable {
    var angle: Double
    var width: CGFloat = 246
    var opensSideways = false

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        Image(angle <= -90 ? "pizza-box-top-none" : "pizza-box-top")
            .resizable().scaledToFit()
            .contentTransition(.identity)
            .frame(width: width, height: width * 256 / 246)
            .rotation3DEffect(.degrees(angle), axis: (x: opensSideways ? 0 : 1, y: opensSideways ? 1 : 0, z: 0),
                              anchor: opensSideways ? .trailing : .top, perspective: 0.18)
    }
}

/// 누르는 동안에도 박스의 투명도를 바꾸지 않는다.
private struct PizzaBoxButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}
