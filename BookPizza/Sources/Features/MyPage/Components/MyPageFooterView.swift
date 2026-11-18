//
//  MyPageFooterView.swift
//  BookPizza
//

import SwiftUI

/// 로그인 여부와 관계없이 마이페이지 하단에서 사용하는 정책·문의·버전 영역
struct MyPageFooterView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.openURL) private var openURL
    @State private var isShowingMailFallback = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Layout.spacing) {
                links
                versionLabel
            }
            .fixedSize(horizontal: true, vertical: false)
            VStack(spacing: 12) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Layout.spacing) { links }
                        .fixedSize(horizontal: true, vertical: false)
                    VStack(spacing: 12) { links }
                }
                versionLabel
            }
        }
        .buttonStyle(.plain)
        .font(Font.Pretendard.caption3)
        .foregroundStyle(Color.textSecondary)
        .frame(maxWidth: .infinity)
        .alert("메일 앱을 열 수 없어요", isPresented: $isShowingMailFallback) {
            Button("이메일 주소 복사") {
                SupportMail.copyAddress()
            }
            Button("확인", role: .cancel) {}
        } message: {
            Text("아래 주소로 문의해 주세요.\n\(PolicyInfo.contactEmail)")
        }
    }
    @ViewBuilder
    private var links: some View {
        NavigationLink {
            PolicyDocumentView(title: String(localized: "이용약관"), spokenTitle: voiceOver("profile.policy.terms", "이용약관"), document: .termsOfService)
        } label: {
            Text("이용약관")
        }
        .accessibilityLabel(voiceOver("profile.policy.terms", "이용약관"))

        NavigationLink {
            PolicyDocumentView(title: String(localized: "개인정보처리방침"), spokenTitle: voiceOver("profile.policy.privacy", "개인정보 처리방침"), document: .privacyPolicy)
        } label: {
            Text("개인정보 처리방침")
        }
        .accessibilityLabel(voiceOver("profile.policy.privacy", "개인정보 처리방침"))

        Button("문의하기", action: openSupportMail)
            .accessibilityLabel(voiceOver("profile.contact", "문의하기"))
            .accessibilityHint(voiceOver("profile.contact.hint", "메일 앱에서 문의 메일을 작성해요"))
    }

    private var versionLabel: some View {
        Text("App version \(Self.appVersion)")
            .accessibilityLabel(voiceOver("profile.version", "앱 버전 \(Self.appVersion)"))
    }

}

private extension MyPageFooterView {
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
        static let spacing: CGFloat = 20
    }
}

#Preview {
    NavigationStack {
        MyPageFooterView()
            .padding()
    }
}
