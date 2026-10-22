//
//  TabScreenTitle.swift
//  BookPizza
//
//  Created by kosoobin on 10/23/26.
//

import SwiftUI

/// 메인 탭(홈 · 교환독서 · 책장 · 마이페이지) 화면 맨 위의 큰 제목
/// - 글꼴 · 자간 · 색 · 접근성(제목 표시)을 한 곳에서 관리해서 탭마다 제목 모양이 달라지지 않게 한다
/// - 사용: TabScreenTitle("마이페이지")
struct TabScreenTitle: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(Font.Pretendard.display)
            .tracking(TabScreenLayout.titleTracking)
            .foregroundStyle(Color.textPrimary)
            .accessibilityAddTraits(.isHeader) // VoiceOver가 "제목"으로 읽음
    }
}

/// 메인 탭 화면 공통 여백 (피그마 기준)
/// - 탭마다 따로 쓰던 32, 16, -0.56 같은 숫자를 여기 한 곳으로 모은다
enum TabScreenLayout {
    /// 화면 좌우 여백
    static let horizontalPadding: CGFloat = 32
    /// 화면 위 · 아래 여백 (안전 영역 기준)
    static let verticalPadding: CGFloat = 32
    /// 제목과 바로 아래 내용 사이 간격
    static let titleSpacing: CGFloat = 32
    /// 제목(.display) 자간
    static let titleTracking: CGFloat = -0.56
}

extension View {
    /// 메인 탭 화면 내용에 공통 여백 적용 (좌우 · 위아래) + 가로 전체 폭 사용
    /// - 창 크기가 바뀌어도(Split View, 스테이지 매니저) 좌우 여백은 그대로, 내용 폭만 늘어나고 줄어든다
    func tabScreenPadding() -> some View {
        padding(.horizontal, TabScreenLayout.horizontalPadding)
            .padding(.vertical, TabScreenLayout.verticalPadding)
            .frame(maxWidth: .infinity, alignment: .topLeading)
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
}
