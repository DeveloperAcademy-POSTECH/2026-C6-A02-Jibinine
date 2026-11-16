//
//  NotificationBellButton.swift
//  BookPizza
//
//  Created by kosoobin on 11/13/26.
//

import SwiftUI
import UIKit

/// 알림 버튼 (안 읽은 알림이 있으면 점 표시, 누르면 알림 목록)
/// - 놓는 자리 (피그마: 탭 바와 같은 줄의 오른쪽 끝)
///   - iPad·Duo: 화면 위 오른쪽 끝에 겹쳐 그린다 → .notificationBellOverlay(isVisible:)
///     툴바(내비게이션 바)에 넣지 않는 이유: 툴바에 항목이 생기면 내비게이션 바 높이·스크롤 가장자리 효과가 바뀌어
///     탭마다 제목 위치가 달라진다. 겹쳐 그리면 화면 배치는 그대로이고, iOS 버전과 상관없이 네 탭이 같은 자리에 온다
///   - 교환독서 가로 분할(오른쪽에 방 상세)만 방 상세의 설정 버튼 옆 툴바에 둔다 → .notificationBellToolbar()
///   - iPhone: 탭 바가 화면 아래에 있어서, 위쪽 로고 헤더 줄 오른쪽 끝에 둔다 → phoneTabHeader { NotificationBellButton() }
/// - 누르면 알림 목록: iPad는 버튼 아래 팝오버, iPhone은 아래에서 올라오는 시트
///   (.popover는 화면이 좁으면 스스로 시트로 바뀐다. 시트일 때 쓸 높이는 presentationDetents로 정한다)
/// - 알림함은 로그인했을 때만 있다 (MainTabView가 환경값으로 내려줌) → 게스트면 버튼을 그리지 않는다
/// - 알림을 누르면 목록을 먼저 닫고 나서 @Environment(\.openNotification)으로 이동한다
///   (목록이 떠 있는 채로 화면을 바꾸면 팝오버·시트가 이동한 화면 위에 남거나 전환이 꼬일 수 있다)
struct NotificationBellButton: View {
    /// 버튼 모양
    enum Style {
        /// 일반 버튼: 아이콘 24 + 누르기 쉬운 44×44 영역 (iPhone 로고 헤더)
        case plain
        /// 탭 바 줄 버튼: 탭 바와 같은 높이(44)의 유리 원형 (iPad·Duo, 겹쳐 그릴 때)
        case glassCircle
        /// 툴바 버튼: 아이콘만 그리고 크기·배경은 툴바가 정한다 (옆의 설정 버튼과 같은 모양이 되게)
        case toolbarIcon
    }

    var style: Style = .plain

    @Environment(NotificationInbox.self) private var inbox: NotificationInbox?
    @Environment(\.openNotification) private var openNotification
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isPresented = false
    /// 목록에서 고른 알림의 갈 곳 (목록이 닫힌 뒤 이동)
    @State private var pendingDestination: HomeNotificationDestination?

    var body: some View {
        if let inbox {
            Button {
                isPresented = true
            } label: {
                label(unreadCount: inbox.unreadCount)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(voiceOver("notifications.button", "알림"))
            .accessibilityValue(inbox.unreadCount > 0
                ? voiceOver("notifications.button.unread", "읽지 않은 알림 \(inbox.unreadCount)개")
                : voiceOver("notifications.button.none", "새 알림 없음"))
            .popover(isPresented: $isPresented, arrowEdge: .top) {
                NotificationListView(inbox: inbox) { destination in
                    pendingDestination = destination
                    isPresented = false
                }
                // iPad 팝오버 크기 (접근성 글자 크기에서는 한 줄에 더 많이 들어가도록 넓힌다)
                .frame(
                    idealWidth: dynamicTypeSize.isAccessibilitySize ? 600 : 420,
                    idealHeight: dynamicTypeSize.isAccessibilitySize ? 720 : 560
                )
                // iPhone 시트 높이 (팝오버일 때는 무시된다)
                .presentationDetents([.medium, .large])
            }
            // 목록을 닫은 다음에 이동한다 (isPresented가 false로 바뀌는 시점)
            .onChange(of: isPresented) { _, isPresented in
                guard !isPresented, let destination = pendingDestination else { return }
                pendingDestination = nil
                openNotification(destination)
            }
        }
    }

    /// 유리 원형 버튼 지름 = iPad 떠 있는 탭 바 높이 (실기기 스크린샷 기준 44pt)
    static let glassDiameter = TabHeaderMetrics.touchSize

    /// 종 아이콘 + 안 읽음 점 (아이콘 색은 탭 바 아이콘과 같은 강조색)
    @ViewBuilder
    private func label(unreadCount: Int) -> some View {
        let icon = Image("alarm")
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .foregroundStyle(Color.iconAccent)
            .frame(width: TabHeaderMetrics.iconSize, height: TabHeaderMetrics.iconSize)
            .overlay(alignment: .topTrailing) {
                if unreadCount > 0 {
                    Circle()
                        .fill(Color.iconNotificationBadge)
                        .frame(width: 8, height: 8)
                        .offset(x: 1, y: -1)
                }
            }
        switch style {
        case .plain:
            icon
                .frame(width: TabHeaderMetrics.touchSize, height: TabHeaderMetrics.touchSize) // 누르기 쉬운 최소 크기
                .contentShape(Rectangle())
        case .toolbarIcon:
            icon
        case .glassCircle:
            if #available(iOS 26.0, *) {
                icon
                    .frame(width: Self.glassDiameter, height: Self.glassDiameter)
                    .contentShape(Circle())
                    .glassEffect(.regular.interactive(), in: Circle())
            } else {
                // iOS 26 전에는 유리 효과가 없어서, 같은 크기의 반투명 원형 배경(머티리얼)으로 대신한다
                icon
                    .frame(width: Self.glassDiameter, height: Self.glassDiameter)
                    .background(.regularMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 0.5))
                    .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
                    .contentShape(Circle())
            }
        }
    }
}

// MARK: - iPad·Duo: 화면 위 오른쪽 끝에 겹쳐 그리기 (기본)

/// 탭 바 줄 오른쪽 끝에 알림 버튼을 겹쳐 그린다
/// - 화면 배치(제목 위치, 내비게이션 바, 스크롤)에는 영향이 없다
/// - 세로 위치: 상태 막대 바로 아래 = 떠 있는 탭 바 윗변과 같은 높이 (버튼 지름 44 = 탭 바 높이라 위·아래·가운데가 다 맞는다)
/// - 오른쪽 여백: 본문 좌우 여백과 같게
/// - 네 탭 모두 iPad에서 투명한 내비게이션 바를 쓰므로 NavigationStack 바깥에 붙여야 한다
///   (안쪽에 붙이면 투명한 내비게이션 바가 위에 덮여서 버튼이 눌리지 않을 수 있다)
///   그래서 탭의 첫 화면일 때만 보이도록 isVisible로 받는다 (예: path.isEmpty)
private struct NotificationBellOverlayModifier: ViewModifier {
    let isVisible: Bool
    let showsLogo: Bool
    @Environment(\.voiceOverLocalization) private var voiceOver

    @Environment(NotificationInbox.self) private var inbox: NotificationInbox?
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.isDuoDevice) private var isDuoDevice

    /// 상태 막대 아래에서 버튼 윗변까지 (iPad 실기기 스크린샷: 탭 바 윗변이 상태 막대 바로 아래라 0)
    private static let topOffsetBelowStatusBar: CGFloat = 0

    /// 지금 창의 상태 막대 높이 (본문 위 안전 영역에는 탭 바·내비게이션 바 자리도 들어 있어서 따로 구한다)
    private var statusBarHeight: CGFloat {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        return scene?.statusBarManager?.statusBarFrame.height ?? 24
    }

    /// iPhone(로고 헤더에 버튼이 있음)이 아니고, 로그인했고, 탭 첫 화면일 때
    private var showsHeader: Bool {
        isVisible && (showsLogo || inbox != nil) && !windowLayout.usesCenteredTabHeader(isDuoDevice: isDuoDevice)
    }

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if showsHeader {
                HStack(spacing: 0) {
                    if showsLogo {
                        Image("reto-illust-logo")
                            .resizable().scaledToFit()
                            .frame(width: TabHeaderMetrics.wideLogoSize, height: TabHeaderMetrics.wideLogoSize)
                            .frame(width: TabHeaderMetrics.touchSize, height: TabHeaderMetrics.touchSize, alignment: .leading)
                            .accessibilityLabel(voiceOver("home.title.phone", "RETO, 홈"))
                            .accessibilityAddTraits(.isHeader)
                    }
                    Spacer(minLength: 0)
                    NotificationBellButton(style: .glassCircle)
                }
                .padding(.top, statusBarHeight + Self.topOffsetBelowStatusBar)
                .padding(.horizontal, windowLayout.horizontalPadding)
                .ignoresSafeArea(.container, edges: .top)
            }
        }
    }
}

extension View {
    /// 탭 바 줄 오른쪽 끝에 알림 버튼 (iPad·Duo)
    /// - isVisible: 탭 첫 화면일 때만 true (예: path.isEmpty. 화면을 밀어 넣지 않는 탭은 기본값 그대로)
    func notificationBellOverlay(isVisible: Bool = true, showsLogo: Bool = false) -> some View {
        modifier(NotificationBellOverlayModifier(isVisible: isVisible, showsLogo: showsLogo))
    }
}

// MARK: - 교환독서 가로 분할: 방 상세 툴바

/// 교환독서 가로 분할에서 오른쪽 방 상세의 툴바(설정 버튼 옆)에 알림 버튼을 둔다
/// - 그 자리에는 이미 설정 버튼이 있어서, 겹쳐 그리면 설정 버튼을 가린다 → 같은 툴바에 나란히 둔다
/// - 방 상세는 원래 툴바에 설정 버튼이 있는 화면이라, 툴바 항목이 하나 늘어도 화면 배치는 바뀌지 않는다
/// - iPhone이거나 로그인 전이면 넣지 않는다
private struct NotificationBellToolbarModifier: ViewModifier {
    @Environment(NotificationInbox.self) private var inbox: NotificationInbox?

    func body(content: Content) -> some View {
        if AppLayout.isPhone || inbox == nil {
            content
        } else {
            content.toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NotificationBellButton(style: .toolbarIcon)
                }
            }
        }
    }
}

extension View {
    /// 교환독서 가로 분할의 방 상세 툴바에 알림 버튼
    func notificationBellToolbar() -> some View {
        modifier(NotificationBellToolbarModifier())
    }
}
