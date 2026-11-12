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
/// - 제목 줄 오른쪽 끝에 버튼을 둘 수 있다: TabScreenTitle("홈") { NotificationBellButton() }
///   (trailing이 없으면 예전처럼 제목 글자만 그린다)
struct TabScreenTitle<Trailing: View>: View {
    @Environment(\.isDuoDevice) private var isDuoDevice
    let title: String
    private let anchorsAccessibilityTitle: Bool
    private let accessibilityTitle: String?
    private let trailing: Trailing

    init(
        _ title: String,
        anchorsAccessibilityTitle: Bool = false,
        accessibilityTitle: String? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.anchorsAccessibilityTitle = anchorsAccessibilityTitle
        self.accessibilityTitle = accessibilityTitle
        self.trailing = trailing()
    }

    var body: some View {
        if !AppLayout.isPhone || isDuoDevice {
            if Trailing.self == EmptyView.self {
                titleText
            } else {
                // 제목은 왼쪽, 버튼은 오른쪽 끝
                HStack(alignment: .center, spacing: 12) {
                    titleText
                    Spacer(minLength: 0)
                    trailing
                }
            }
        }
    }

    private var titleText: some View {
        Text(title)
            .font(Font.Pretendard.display)
            .tracking(TabScreenLayout.titleTracking)
            .foregroundStyle(Color.textPrimary)
            .accessibilityLabel(accessibilityTitle ?? "", isEnabled: accessibilityTitle != nil)
            .accessibilityAddTraits(.isHeader)
            .tabScreenTitleAccessibilityAnchor(anchorsAccessibilityTitle)
    }
}

extension TabScreenTitle where Trailing == EmptyView {
    /// 오른쪽 버튼 없이 제목만 (기존 사용처)
    init(_ title: String, anchorsAccessibilityTitle: Bool = false, accessibilityTitle: String? = nil) {
        self.init(title, anchorsAccessibilityTitle: anchorsAccessibilityTitle, accessibilityTitle: accessibilityTitle) {
            EmptyView()
        }
    }
}

/// 메인 탭 화면 공통 여백 (피그마 기준)
/// - 탭마다 따로 쓰던 32, 16, -0.56 같은 숫자를 여기 한 곳으로 모은다
enum TabScreenLayout {
    /// 화면 위 · 아래 여백 (안전 영역 기준)
    static let verticalPadding: CGFloat = 32
    /// 제목과 바로 아래 내용 사이 간격
    static let titleSpacing: CGFloat = 32
    /// 제목(.display) 자간
    static let titleTracking: CGFloat = -0.56
}

extension View {
    /// 일반 iPhone 메인 화면에서 로고와 불투명한 배경을 스크롤 영역 밖에 고정한다.
    func phoneTabHeader(
        _ title: String,
        anchorsAccessibilityTitle: Bool = false,
        accessibilityTitle: String? = nil
    ) -> some View {
        phoneTabHeader(title, anchorsAccessibilityTitle: anchorsAccessibilityTitle, accessibilityTitle: accessibilityTitle) {
            EmptyView()
        }
    }

    /// 위와 같고, 로고 줄 오른쪽 끝에 버튼을 둔다 (예: 알림 버튼)
    func phoneTabHeader<Trailing: View>(
        _ title: String,
        anchorsAccessibilityTitle: Bool = false,
        accessibilityTitle: String? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        modifier(PhoneTabHeader(
            accessibilityTitle: accessibilityTitle ?? "RETO, \(title)",
            anchorsAccessibilityTitle: anchorsAccessibilityTitle,
            trailing: trailing()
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

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, windowLayout.horizontalPadding)
            .padding(.top, TabScreenLayout.verticalPadding)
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

    @ViewBuilder
    func body(content: Content) -> some View {
        if AppLayout.isPhone && !isDuoDevice {
            content.safeAreaInset(edge: .top, spacing: 0) {
                Image("reto-illust-logo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 32, height: 32)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .accessibilityLabel(accessibilityTitle)
                    .accessibilityAddTraits(.isHeader)
                    .tabScreenTitleAccessibilityAnchor(anchorsAccessibilityTitle)
                    // 로고 줄 높이(32)는 그대로 두고 오른쪽 끝에 겹쳐 둔다 (버튼 터치 영역 44가 위아래로 조금 넘쳐도 헤더 높이는 안 바뀜)
                    // 로고의 접근성 설정(숨김·제목) 뒤에 붙여서 버튼은 따로 읽힌다
                    .overlay(alignment: .trailing) {
                        trailing
                            .padding(.trailing, windowLayout.horizontalPadding - 10)
                    }
                    .padding(.top, 12)
                    .padding(.bottom, 20)
                    .background(Color.surfaceCanvas.ignoresSafeArea(edges: .top))
            }
        } else {
            content
        }
    }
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
