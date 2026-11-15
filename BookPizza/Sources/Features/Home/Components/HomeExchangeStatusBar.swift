import SwiftUI

/// 홈에서는 진행 상태만 안내하고, 방 선택과 읽기는 교환독서 탭에서 이어간다.
struct HomeExchangeStatusBar: View {
    let roomCount: Int
    let isGuest: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 12) {
                Image("book").renderingMode(.template).resizable().scaledToFit()
                    .frame(width: 24, height: 24).accessibilityHidden(true)
                Text(isGuest ? "로그인하고 함께읽기" : (roomCount > 0 ? "함께 읽는 방 \(roomCount)개" : "함께 읽기 시작하기"))
                    .font(Font.Pretendard.headline)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Image("chevron-right").renderingMode(.template).resizable().scaledToFit()
                    .frame(width: 20, height: 20).accessibilityHidden(true)
            }
            .foregroundStyle(isGuest ? Color.textOnAccent : Color.textAccent)
            .padding(.horizontal, 20).padding(.vertical, 16)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(isGuest ? Color.actionPrimaryBackground : Color.surfaceEmphasized,
                        in: RoundedRectangle(cornerRadius: 20))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(isGuest ? "로그인 화면을 열어요." : "교환독서 탭에서 방을 선택하고 읽기를 이어가요.")
        .accessibilityIdentifier("home.exchangeBar")
    }
}
