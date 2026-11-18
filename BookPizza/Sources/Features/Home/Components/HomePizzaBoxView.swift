import SwiftUI

/// 홈과 방 상세에서 같은 뚜껑을 사용하고, 목록의 기준 좌표를 홈 전체에 전달한다.
struct HomePizzaBoxView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Binding var isExpanded: Bool
    let hasPizzas: Bool
    let pizzaCount: Int
    var opensSideways = false

    var body: some View {
        GeometryReader { geometry in
            let boxWidth = geometry.size.width
            let boxHeight = geometry.size.height
            Button {
                withAnimation(reduceMotion ? nil : .spring(response: 0.65, dampingFraction: 0.9)) {
                    isExpanded.toggle()
                }
            } label: {
                ZStack(alignment: .topLeading) {
                    Image(hasPizzas ? "pizza-box-bottom" : HomeAssets.emptyPizzaBoxBottom)
                        .resizable().scaledToFit()
                        .frame(width: boxWidth, height: boxWidth * 245 / 246)
                    PizzaBoxLid(angle: isExpanded ? (opensSideways ? -165 : -100) : 0,
                                width: boxWidth, opensSideways: opensSideways)
                }
                .frame(width: boxWidth, height: boxHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(minWidth: 44, minHeight: 44)
            .anchorPreference(key: HomePizzaBoxAnchorKey.self, value: .bounds) { $0 }
            .accessibilityIdentifier("home.pizzaBoxToggle")
            .accessibilityLabel(voiceOver("home.section.pizzas", "함께 구운 피자"))
            .accessibilityValue(isExpanded
                ? voiceOver("home.pizzaBox.openCount", "열림, \(pizzaCount)개")
                : voiceOver("home.pizzaBox.closed", "닫힘"))
            .accessibilityHint(isExpanded
                ? voiceOver("home.pizzaBox.closeHint", "다시 누르면 피자 상자를 닫아요.")
                : voiceOver("home.pizzaBox.openHint", "피자 상자를 열어 함께 완독한 방을 확인해요."))
            .accessibilityAction(named: Text(voiceOver("home.pizzaBox.closeAction", "피자 상자 닫기"))) { isExpanded = false }
        }
    }
}

struct HomePizzaBoxAnchorKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

/// 상자 밖으로 펼쳐진 영역도 터치·스크롤되도록, 하단 버튼이 아닌 홈 전체 위에 표시한다.
struct HomePizzaBoxContents: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    let rooms: [RoomCardDisplayData]
    var isGuest = false
    var usesHorizontalLayout = false
    let anchor: CGRect
    let availableSize: CGSize
    let coverAssetName: (String) -> String?
    let onOpenRoom: (String) -> Void

    var body: some View {
        let diameter = max(44, anchor.width * 0.79)
        // 맨 아래 피자의 중심을 기기 크기와 관계없이 상자 본체의 중심에 맞춘다.
        let bottom = anchor.minY + anchor.width * 245 / 246 / 2 + diameter / 2 + 8
        let maximumHeight = min(340, max(120, availableSize.height * 0.42), max(diameter + 16, bottom - 16))
        let height = HomeCompletedPizzasView.height(roomCount: rooms.count, diameter: diameter, maximum: maximumHeight)
        if rooms.isEmpty {
            Text(isGuest ? String(localized: "로그인하고 교환독서를 시작해요.") : String(localized: "아직 함께 구운\n피자가 없어요."))
                .accessibilityLabel(isGuest
                    ? voiceOver("home.pizzas.guest", "로그인하고 교환독서를 시작해요.")
                    : voiceOver("home.pizzas.empty", "아직 함께 구운 피자가 없어요."))
                .font(Font.Pretendard.caption)
                .foregroundStyle(Color.textOnAccent)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .frame(width: 112)
                .background(Color.overlayScrim, in: RoundedRectangle(cornerRadius: 16))
                .position(x: max(72, anchor.midX), y: anchor.minY - 38)
                .allowsHitTesting(false)
                .transition(.opacity)
        } else {
            let maximumWidth = max(diameter + 16, availableSize.width - anchor.midX + diameter / 2 - 24)
            let width = HomeCompletedPizzasView.height(roomCount: rooms.count, diameter: diameter, maximum: maximumWidth)
            HomeCompletedPizzasView(rooms: rooms, pizzaDiameter: diameter, maximumHeight: maximumHeight,
                                    maximumWidth: usesHorizontalLayout ? maximumWidth : nil,
                                    coverAssetName: coverAssetName, onOpenRoom: onOpenRoom)
                .position(x: usesHorizontalLayout ? anchor.midX - diameter / 2 - 8 + width / 2 : anchor.midX,
                          y: usesHorizontalLayout ? anchor.minY + anchor.width * 245 / 246 / 2 : bottom - height / 2)
                .transition(.opacity)
        }
    }
}
