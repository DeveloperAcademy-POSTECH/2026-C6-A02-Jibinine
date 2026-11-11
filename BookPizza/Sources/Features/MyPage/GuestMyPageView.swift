//
//  GuestMyPageView.swift
//  BookPizza
//

import SwiftUI

/// 로그인 전 마이페이지. 사용자 데이터 대신 로그인 필요 상태와 공용 정책 링크를 표시합니다.
struct GuestMyPageView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
                    TabScreenTitle("마이페이지", accessibilityTitle: voiceOver("tab.myPage", "마이페이지"))
                    profileSection
                    unavailableSection(title: "책 위시리스트", spokenTitle: voiceOver("profile.wishlist.title", "책 위시리스트"))
                    unavailableSection(title: "내가 쓴 리뷰", spokenTitle: voiceOver("profile.reviews.title", "내가 쓴 리뷰"))
                    Spacer(minLength: 0)
                    MyPageFooterView()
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
    var profileSection: some View {
        HStack {
            MyPageSectionHeader(title: "프로필", showsChevron: false)
                .accessibilityLabel(voiceOver("profile.section", "프로필"))

            Spacer()

            Text("로그인이 필요합니다.")
                .font(Font.Pretendard.body)
                .foregroundStyle(Color.textSecondary)
                .accessibilityLabel(voiceOver("profile.guest.signInRequired", "로그인이 필요합니다."))
        }
    }

    /// Guest에게 전체보기 이동을 제공하지 않고 로그인 필요 상태만 안내합니다.
    func unavailableSection(title: String, spokenTitle: String) -> some View {
        VStack(alignment: .leading, spacing: Layout.sectionHeaderSpacing) {
            MyPageSectionHeader(title: title, showsChevron: false)
                .accessibilityLabel(spokenTitle)

            Text("로그인 후 이용할 수 있어요.")
                .font(Font.Pretendard.caption)
                .foregroundStyle(Color.textSecondary)
                .accessibilityLabel(voiceOver("profile.guest.instructions", "로그인 후 이용할 수 있어요."))
                .frame(maxWidth: .infinity, minHeight: Layout.unavailableHeight)
                .background(
                    Color.surfaceCard,
                    in: .rect(cornerRadius: Layout.cardCornerRadius)
                )
        }
    }

    enum Layout {
        static let sectionSpacing: CGFloat = 32
        static let sectionHeaderSpacing: CGFloat = 12
        static let unavailableHeight: CGFloat = 80
        static let cardCornerRadius: CGFloat = 16
    }
}

#Preview {
    NavigationStack {
        GuestMyPageView()
    }
}
