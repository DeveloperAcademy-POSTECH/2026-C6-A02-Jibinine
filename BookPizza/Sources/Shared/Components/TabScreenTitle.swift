//
//  TabScreenTitle.swift
//  BookPizza
//
//  Created by kosoobin on 10/23/26.
//

import SwiftUI

/// 스크롤 본문 안의 iPad용 큰 제목. iPhone 로고는 고정 헤더에서 표시한다.
/// - 글꼴 · 자간 · 색 · 접근성(제목 표시)을 한 곳에서 관리해서 탭마다 제목 모양이 달라지지 않게 한다
/// - 사용: TabScreenTitle("마이페이지")
struct TabScreenTitle: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        if !AppLayout.isPhone {
            Text(title)
                .font(Font.Pretendard.display)
                .tracking(TabScreenLayout.titleTracking)
                .foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

/// 메인 탭 화면 공통 여백 (피그마 기준)
/// - 탭마다 따로 쓰던 32, 16, -0.56 같은 숫자를 여기 한 곳으로 모은다
enum TabScreenLayout {
    /// 화면 좌우 여백
    static var horizontalPadding: CGFloat { AppLayout.horizontalPadding }
    /// 화면 위 · 아래 여백 (안전 영역 기준)
    static let verticalPadding: CGFloat = 32
    /// 제목과 바로 아래 내용 사이 간격
    static let titleSpacing: CGFloat = 32
    /// 제목(.display) 자간
    static let titleTracking: CGFloat = -0.56
}

extension View {
    /// iPhone 메인 화면에서만 로고와 불투명한 배경을 스크롤 영역 밖에 고정한다.
    func phoneTabHeader(_ title: String) -> some View {
        modifier(PhoneTabHeader(title: title))
    }

    /// 메인 탭 화면 내용에 공통 여백 적용 (좌우 · 위아래) + 가로 전체 폭 사용
    /// - 창 크기가 바뀌어도(Split View, 스테이지 매니저) 좌우 여백은 그대로, 내용 폭만 늘어나고 줄어든다
    func tabScreenPadding() -> some View {
        modifier(TabScreenPadding())
    }
}

private struct TabScreenPadding: ViewModifier {
    @Environment(\.isDuoDevice) private var isDuoDevice
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, TabScreenLayout.horizontalPadding)
            .padding(.top, isDuoDevice ? 12 : TabScreenLayout.verticalPadding)
            .padding(.bottom, TabScreenLayout.verticalPadding)
            .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

private struct PhoneTabHeader: ViewModifier {
    @Environment(\.isDuoDevice) private var isDuoDevice
    let title: String

    @ViewBuilder
    func body(content: Content) -> some View {
        if AppLayout.isPhone {
            content.safeAreaInset(edge: .top, spacing: 0) {
                Image("reto-illust-logo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 40, height: 40)
                    .frame(maxWidth: .infinity, alignment: isDuoDevice ? .leading : .center)
                    .padding(.horizontal, isDuoDevice ? 20 : 0)
                    // Duo는 로고와 본문 사이를 좁히고, 일반 iPhone의 기존 여백은 유지한다.
                    .padding(.top, isDuoDevice ? 4 : 12)
                    .padding(.bottom, isDuoDevice ? 8 : 20)
                    .background(Color.surfaceCanvas.ignoresSafeArea(edges: .top))
                    .accessibilityLabel("RETO, \(title)")
                    .accessibilityAddTraits(.isHeader)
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
