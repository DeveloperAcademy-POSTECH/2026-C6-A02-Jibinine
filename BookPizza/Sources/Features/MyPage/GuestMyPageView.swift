//
//  GuestMyPageView.swift
//  BookPizza
//

import SwiftUI

/// 로그인 전 마이페이지. 교환독서 탭과 같은 로그인 필요 화면과 공용 정책 링크를 표시합니다.
struct GuestMyPageView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
                    TabScreenTitle("마이페이지", accessibilityTitle: voiceOver("tab.myPage", "마이페이지"))
                    // 안내 카드가 남은 높이를 채우고 하단 링크는 카드 바로 아래에 붙인다
                    VStack(spacing: Layout.footerSpacing) {
                        LoginRequiredCard()
                        MyPageFooterView()
                    }
                }
                .tabScreenPadding()
                .frame(minHeight: geometry.size.height, alignment: .top)
            }
        }
        .phoneTabHeader("마이페이지", accessibilityTitle: voiceOver("profile.phoneTitle", "RETO, 마이페이지"))
        .background(Color.surfaceCanvas)
        .toolbar(.hidden, for: .navigationBar)
    }
}

private extension GuestMyPageView {
    enum Layout {
        static let sectionSpacing: CGFloat = 32
        static let footerSpacing: CGFloat = 16
    }
}

#Preview {
    NavigationStack {
        GuestMyPageView()
    }
}
