import SwiftUI

/// 홈에서는 진행 상태만 안내하고, 방 선택과 읽기는 교환독서 탭에서 이어간다.
struct HomeExchangeStatusBar: View {
    let roomCount: Int
    let isGuest: Bool
    var loadPhase: ListLoadState.Phase? = nil
    let onSelect: () -> Void

    private var title: String {
        if let loadPhase {
            return loadPhase == .failed ? String(localized: "불러오지 못했어요. 다시 시도") : String(localized: "교환독서 정보를 불러오는 중이에요.")
        }
        return isGuest ? String(localized: "로그인하고 함께읽기") : (roomCount > 0 ? String(localized: "진행 중인 교환독서 \(roomCount)개") : String(localized: "진행 중인 교환독서가 없어요."))
    }

    private var isPrimary: Bool { isGuest && loadPhase == nil }

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 12) {
                Group {
                    if let loadPhase, loadPhase != .failed {
                        ProgressView()
                    } else {
                        Image("book").renderingMode(.template).resizable().scaledToFit()
                    }
                }
                .frame(width: 24, height: 24).accessibilityHidden(true)
                Text(title)
                    .font(Font.Pretendard.headline)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Group {
                    if loadPhase == .failed {
                        Image(systemName: "arrow.clockwise").resizable().scaledToFit()
                    } else {
                        Image("chevron-right").renderingMode(.template).resizable().scaledToFit()
                            .opacity(loadPhase == nil ? 1 : 0)
                    }
                }
                .frame(width: 20, height: 20).accessibilityHidden(true)
            }
            .foregroundStyle(isPrimary ? Color.textOnAccent : Color.textAccent)
            .padding(.horizontal, 20).padding(.vertical, 16)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(isPrimary ? Color.actionPrimaryBackground : Color.surfaceEmphasized,
                        in: RoundedRectangle(cornerRadius: 20))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(loadPhase != nil && loadPhase != .failed)
        .accessibilityHint(loadPhase == .failed ? String(localized: "교환독서 정보를 다시 불러와요.") : (isGuest ? String(localized: "로그인 화면을 열어요.") : (roomCount == 0 ? String(localized: "방 만들기·참여 메뉴를 열어요.") : String(localized: "교환독서 탭에서 방을 선택하고 읽기를 이어가요."))))
        .accessibilityIdentifier("home.exchangeBar")
    }
}
