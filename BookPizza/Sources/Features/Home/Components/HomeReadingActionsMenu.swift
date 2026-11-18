import SwiftUI

struct HomeExchangeStatusAnchor: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = nextValue() ?? value }
}

/// 상태 바를 기준으로 펼쳐지는 방 만들기·참여 메뉴. 본문의 크기는 바꾸지 않는다.
struct HomeReadingActionsMenu: View {
    let anchor: CGRect
    let availableSize: CGSize
    let onClose: () -> Void
    let onCreate: () -> Void
    let onJoin: () -> Void
    @AccessibilityFocusState private var focusesCreate: Bool

    var body: some View {
        let compact = AppLayout.isPhone || availableSize.width < 650
        ZStack(alignment: .topLeading) {
            Color.overlayScrim.ignoresSafeArea()
                .contentShape(Rectangle()).onTapGesture(perform: onClose)
                .accessibilityHidden(true)
            let layout = compact ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
            layout {
                action(String(localized: "새 방 만들기"), icon: "book", identifier: "home.reading.create", perform: onCreate)
                    .accessibilityFocused($focusesCreate)
                action(String(localized: "초대코드로 참여하기"), icon: "invite", identifier: "home.reading.join", perform: onJoin)
            }
            .frame(width: anchor.width)
            .position(x: anchor.midX, y: anchor.maxY - (compact ? 124 : 56) / 2)
        }
        .frame(width: availableSize.width, height: availableSize.height)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onClose)
        .task { focusesCreate = true }
    }

    private func action(_ title: String, icon: String, identifier: String, perform: @escaping () -> Void) -> some View {
        Button {
            onClose()
            perform()
        } label: {
            HStack(spacing: 10) {
                Image(icon).renderingMode(.template).resizable().scaledToFit()
                    .frame(width: 24, height: 24).accessibilityHidden(true)
                Text(title).font(Font.Pretendard.headline).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(Color.textAccent)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Color.surfaceCard, in: RoundedRectangle(cornerRadius: 16))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}
