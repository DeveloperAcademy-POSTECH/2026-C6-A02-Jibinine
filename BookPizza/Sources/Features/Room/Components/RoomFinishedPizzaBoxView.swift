import SwiftUI

/// 전원 완독 보상. 박스를 누르면 방 멤버의 토핑이 올라간 완성 피자가 나타난다.
struct RoomFinishedPizzaBoxView: View {
    let roomId: String
    let toppings: [RoomCardCharacter]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOpen = false

    var body: some View {
        Button {
            withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.85)) {
                isOpen.toggle()
            }
        } label: {
            ZStack {
                // 전용 박스 에셋 수령 전 임시 외형. 개폐 상태와 피자 합성은 그대로 재사용한다.
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.selectionChipBackgroundDefault)
                    .overlay {
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(Color.iconAccent, lineWidth: 2)
                    }

                RoomPizzaView(roomId: roomId, toppings: toppings, progress: 1)
                    .frame(width: 92, height: 92)
                    .opacity(isOpen ? 1 : 0)

                lid
                    .rotation3DEffect(.degrees(isOpen ? -115 : 0), axis: (x: 1, y: 0, z: 0),
                                      anchor: .top, perspective: 0.4)
            }
            .frame(width: 120, height: 110)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isOpen ? "완성된 피자, 피자박스 닫기" : "전원 완독, 피자박스 열기")
    }

    private var lid: some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(Color.surfaceEmphasized)
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color.iconAccent, lineWidth: 2)
            }
            .overlay {
                Text("PIZZA")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.textAccent)
            }
    }
}
