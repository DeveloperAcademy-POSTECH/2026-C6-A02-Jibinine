//
//  TabScreenTitle.swift
//  BookPizza
//
//  Created by kosoobin on 10/23/26.
//

import SwiftUI

/// 스크롤 본문 안의 iPad·Duo용 큰 제목. 일반 iPhone 로고는 고정 헤더에서 표시한다.
/// - 글꼴 · 자간 · 색 · 접근성(제목 표시)을 한 곳에서 관리해서 탭마다 제목 모양이 달라지지 않게 한다
/// - 사용: TabScreenTitle("마이페이지")
struct TabScreenTitle: View {
    @Environment(\.isDuoDevice) private var isDuoDevice
    @Environment(\.appWindowLayout) private var windowLayout
    let title: LocalizedStringKey
    private let anchorsAccessibilityTitle: Bool
    private let accessibilityTitle: String?
    private let usesSidebarLayout: Bool

    init(_ title: LocalizedStringKey, anchorsAccessibilityTitle: Bool = false, accessibilityTitle: String? = nil, usesSidebarLayout: Bool = false) {
        self.usesSidebarLayout = usesSidebarLayout
        self.title = title
        self.anchorsAccessibilityTitle = anchorsAccessibilityTitle
        self.accessibilityTitle = accessibilityTitle
    }

    var body: some View {
        if usesSidebarLayout || !windowLayout.usesCenteredTabHeader(isDuoDevice: isDuoDevice) {
            Text(title)
                .font(Font.Pretendard.display)
                .tracking(TabScreenLayout.titleTracking)
                .foregroundStyle(Color.textPrimary)
                .accessibilityLabel(accessibilityTitle ?? "", isEnabled: accessibilityTitle != nil)
                .accessibilityAddTraits(.isHeader)
                .tabScreenTitleAccessibilityAnchor(anchorsAccessibilityTitle)
        }
    }
}

/// 메인 탭 화면 공통 여백 (피그마 기준)
/// - 탭마다 따로 쓰던 32, 16, -0.56 같은 숫자를 여기 한 곳으로 모은다
enum TabScreenLayout {
    /// 화면 위 · 아래 여백 (안전 영역 기준)
    static let verticalPadding: CGFloat = 32
    /// 고정 헤더(로고·알림 줄)와 본문 사이 간격 (iPhone·좁은 iPad 창)
    static let headerContentSpacing: CGFloat = 20
    /// 제목과 바로 아래 내용 사이 간격
    static let titleSpacing: CGFloat = 32
    /// 제목(.display) 자간
    static let titleTracking: CGFloat = -0.56
}

extension View {
    /// iPhone·좁은 iPad에서 중앙 로고와 우측 버튼을 스크롤 영역 밖에 고정한다.
    func phoneTabHeader(
        _ title: LocalizedStringResource,
        anchorsAccessibilityTitle: Bool = false,
        accessibilityTitle: String? = nil,
        usesSidebarLayout: Bool = false,
        backgroundColor: Color = .surfaceCanvas
    ) -> some View {
        phoneTabHeader(title, anchorsAccessibilityTitle: anchorsAccessibilityTitle, accessibilityTitle: accessibilityTitle, usesSidebarLayout: usesSidebarLayout, backgroundColor: backgroundColor) {
            EmptyView()
        }
    }

    /// 위와 같고, 로고 줄 오른쪽 끝에 버튼을 둔다 (예: 알림 버튼)
    func phoneTabHeader<Trailing: View>(
        _ title: LocalizedStringResource,
        anchorsAccessibilityTitle: Bool = false,
        accessibilityTitle: String? = nil,
        usesSidebarLayout: Bool = false,
        backgroundColor: Color = .surfaceCanvas,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        modifier(PhoneTabHeader(
            accessibilityTitle: accessibilityTitle ?? "RETO, \(String(localized: title))",
            anchorsAccessibilityTitle: anchorsAccessibilityTitle,
            trailing: trailing(),
            backgroundColor: backgroundColor,
            usesSidebarLayout: usesSidebarLayout
        ))
    }

    /// 메인 탭 화면 내용에 공통 여백 적용 (좌우 · 위아래) + 가로 전체 폭 사용
    /// - AppLayoutReader를 적용한 화면은 좁은 창에서 좌우 여백을 20으로 줄인다.
    func tabScreenPadding() -> some View {
        modifier(TabScreenPadding())
    }

    @ViewBuilder
    fileprivate func tabScreenTitleAccessibilityAnchor(_ isEnabled: Bool) -> some View {
        if isEnabled {
            accessibilityHidden(true)
                .anchorPreference(key: TabScreenTitleAccessibilityAnchor.self, value: .bounds) { $0 }
        } else {
            self
        }
    }
}

/// 화면에 보이는 제목의 위치를 상위 접근성 그룹에서 사용할 때 전달한다.
struct TabScreenTitleAccessibilityAnchor: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

private struct TabScreenPadding: ViewModifier {
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.isDuoDevice) private var isDuoDevice

    /// 고정 헤더가 있으면 헤더 바로 아래에서 20, 없으면(큰 제목을 본문에 그림) 32
    private var topPadding: CGFloat {
        windowLayout.usesCenteredTabHeader(isDuoDevice: isDuoDevice)
            ? TabScreenLayout.headerContentSpacing
            : TabScreenLayout.verticalPadding
    }

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, windowLayout.horizontalPadding)
            .padding(.top, topPadding)
            .padding(.bottom, TabScreenLayout.verticalPadding)
            .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

private struct PhoneTabHeader<Trailing: View>: ViewModifier {
    @Environment(\.isDuoDevice) private var isDuoDevice
    @Environment(\.appWindowLayout) private var windowLayout
    let accessibilityTitle: String
    let anchorsAccessibilityTitle: Bool
    /// 로고 줄 오른쪽 끝 버튼 (없으면 EmptyView)
    let trailing: Trailing
    let backgroundColor: Color
    let usesSidebarLayout: Bool

    @Environment(RoomStore.self) private var roomStore: RoomStore?
    @Environment(SessionStore.self) private var session: SessionStore?
    @Environment(\.openRoom) private var openRoom
    @State private var showsPizzas = false

    private var completedRooms: [RoomCardDisplayData] {
        (roomStore?.details ?? []).filter { $0.status == .finished }.map { RoomCardDisplayData(detail: $0) }
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if !usesSidebarLayout && windowLayout.usesCenteredTabHeader(isDuoDevice: isDuoDevice) {
            content.safeAreaInset(edge: .top, spacing: 0) {
                HStack {
                    if AppLayout.isPhone {
                        HomePizzaBoxView(isExpanded: $showsPizzas, hasPizzas: !completedRooms.isEmpty,
                                         pizzaCount: completedRooms.count, opensSideways: true)
                            .frame(width: 44, height: 46)
                    } else {
                        Image("reto-illust-logo").resizable().scaledToFit()
                            .frame(width: TabHeaderMetrics.centeredLogoSize, height: TabHeaderMetrics.centeredLogoSize)
                            .accessibilityLabel(accessibilityTitle)
                    }
                    Spacer()
                    trailing
                }
                .frame(height: 44)
                .padding(.horizontal, windowLayout.horizontalPadding)
                // 밀어 넣은 화면의 뒤로가기 버튼과 같은 높이 (iPhone은 시스템 툴바 자리)
                .padding(.top, NavigationHeaderMetrics.topSpacing)
                // 본문과의 간격(20)은 본문 위 여백(tabScreenPadding)이 맡는다
                .background(backgroundColor.ignoresSafeArea(edges: .top))
            }
            .overlayPreferenceValue(HomePizzaBoxAnchorKey.self) { anchor in
                GeometryReader { geometry in
                    if AppLayout.isPhone, showsPizzas, let anchor {
                        HomePizzaTray(rooms: completedRooms, isGuest: session?.currentUser == nil,
                                      box: geometry[anchor], availableSize: geometry.size,
                                      onClose: { showsPizzas = false }) { roomID in
                            showsPizzas = false
                            openRoom(roomID)
                        }
                    }
                }

            }
            .onDisappear { showsPizzas = false }
            .toolbar(.hidden, for: .navigationBar)
        } else {
            content
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(removing: .title)
                .toolbar(.visible, for: .navigationBar)
                .toolbarBackground(.hidden, for: .navigationBar)
        }
    }
}

/// 로고·알림이 공유하는 헤더 치수. 좌우 여백은 AppWindowLayout에서 가져온다.
enum TabHeaderMetrics {
    static let centeredLogoSize: CGFloat = 32
    static let wideLogoSize: CGFloat = 40
    static let touchSize: CGFloat = 44
    static let iconSize: CGFloat = 24
    static let iconTouchInset = (touchSize - iconSize) / 2
}

#Preview {
    ScrollView {
        VStack(alignment: .leading, spacing: TabScreenLayout.titleSpacing) {
            TabScreenTitle("마이페이지")

            RoundedRectangle(cornerRadius: 16)
                .fill(Color.surfaceInput)
                .frame(height: 200)
        }
        .tabScreenPadding()
    }
    .background(Color.surfaceCanvas)
    .phoneTabHeader("홈")
}
