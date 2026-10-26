//
//  GuestMyPageView.swift
//  BookPizza
//

import SwiftUI

/// 로그인 전 마이페이지. 사용자 데이터 대신 로그인 필요 상태와 공용 정책 링크를 표시합니다.
struct GuestMyPageView: View {
    @Environment(\.openURL) private var openURL
    @State private var isShowingMailFallback = false

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
                    TabScreenTitle("마이페이지")
                    profileSection
                    unavailableSection(title: "책 위시리스트")
                    unavailableSection(title: "내가 쓴 리뷰")
                    Spacer(minLength: 0)
                    footer
                }
                .tabScreenPadding()
                .frame(minHeight: geometry.size.height, alignment: .top)
            }
        }
        .analyticsScreen(.myPage)
        .background(Color.surfaceCanvas)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(for: Route.self) { route in
            switch route {
            case .termsOfService:
                PolicyDocumentView(title: "이용약관", document: .termsOfService)
            case .privacyPolicy:
                PolicyDocumentView(title: "개인정보처리방침", document: .privacyPolicy)
            }
        }
        .alert("메일 앱을 열 수 없어요", isPresented: $isShowingMailFallback) {
            Button("이메일 주소 복사") {
                SupportMail.copyAddress()
            }
            Button("확인", role: .cancel) {}
        } message: {
            Text("아래 주소로 문의해 주세요.\n\(PolicyInfo.contactEmail)")
        }
    }
}

private extension GuestMyPageView {
    enum Route: Hashable {
        case termsOfService
        case privacyPolicy
    }

    var profileSection: some View {
        HStack {
            MyPageSectionHeader(title: "프로필", showsChevron: false)

            Spacer()

            Text("로그인이 필요합니다.")
                .font(Font.Pretendard.body)
                .foregroundStyle(Color.textSecondary)
        }
    }

    /// Guest에게 전체보기 이동을 제공하지 않고 로그인 필요 상태만 안내합니다.
    func unavailableSection(title: String) -> some View {
        VStack(alignment: .leading, spacing: Layout.sectionHeaderSpacing) {
            MyPageSectionHeader(title: title, showsChevron: false)

            Text("로그인 후 이용할 수 있어요.")
                .font(Font.Pretendard.caption)
                .foregroundStyle(Color.textSecondary)
                .frame(maxWidth: .infinity, minHeight: Layout.unavailableHeight)
                .background(
                    Color.surfaceCard,
                    in: .rect(cornerRadius: Layout.cardCornerRadius)
                )
        }
    }

    var footer: some View {
        HStack(spacing: Layout.footerSpacing) {
            NavigationLink("이용약관", value: Route.termsOfService)
            NavigationLink("개인정보 처리방침", value: Route.privacyPolicy)
            Button("문의하기", action: openSupportMail)
            Text("App version \(Self.appVersion)")
        }
        .buttonStyle(.plain)
        .font(Font.Pretendard.caption3)
        .foregroundStyle(Color.textSecondary)
        .frame(maxWidth: .infinity)
    }

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-"
    }

    func openSupportMail() {
        guard let url = SupportMail.makeURL() else {
            isShowingMailFallback = true
            return
        }

        openURL(url) { accepted in
            if !accepted {
                isShowingMailFallback = true
            }
        }
    }

    enum Layout {
        static let sectionSpacing: CGFloat = 32
        static let sectionHeaderSpacing: CGFloat = 12
        static let unavailableHeight: CGFloat = 80
        static let cardCornerRadius: CGFloat = 16
        static let footerSpacing: CGFloat = 20
    }
}

#Preview {
    NavigationStack {
        GuestMyPageView()
    }
}
