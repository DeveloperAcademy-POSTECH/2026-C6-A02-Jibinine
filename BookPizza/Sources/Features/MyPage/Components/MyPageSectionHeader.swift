//
//  MyPageSectionHeader.swift
//  BookPizza
//
//  Created by kosoobin on 10/17/26.
//

import SwiftUI

/// "책 위시리스트 >", "내가 쓴 리뷰 >" 같은 섹션 제목
/// - 탭 동작은 이 뷰가 갖지 않음 → 사용하는 쪽에서 NavigationLink / Button으로 감싸기
struct MyPageSectionHeader: View {
    let title: String
    /// 전체보기로 이동할 수 있을 때만 화살표 표시
    var showsChevron = true
    /// 화살표: 제목 글자와 같이 커지되 1.5배까지
    @CappedScaledMetric private var chevronSize: CGFloat = Layout.chevronSize

    var body: some View {
        HStack(spacing: Layout.spacing) {
            Text(title)
                .font(Font.Pretendard.title2)
                .tracking(Layout.titleTracking)
                .foregroundStyle(Color.textPrimary)

            if showsChevron {
                Image("chevron-right")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: chevronSize, height: chevronSize)
                    .foregroundStyle(Color.iconPrimary)
                    .accessibilityHidden(true) // 특정 뷰를 VoiceOver 같은 접근성(Accessibility) 기술에서 완전히 숨겨서 읽히지 않게 만드는 기능
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

private extension MyPageSectionHeader {
    enum Layout {
        static let spacing: CGFloat = 4
        static let chevronSize: CGFloat = 24
        static let titleTracking: CGFloat = -0.36
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 24) {
        MyPageSectionHeader(title: "책 위시리스트")
        MyPageSectionHeader(title: "프로필", showsChevron: false)
    }
    .padding(32)
    .background(Color.surfaceCanvas)
}
