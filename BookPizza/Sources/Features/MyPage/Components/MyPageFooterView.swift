//
//  MyPageFooterView.swift
//  BookPizza
//

import SwiftUI

/// 로그인 여부와 관계없이 마이페이지 하단에서 사용하는 정책·문의·버전 영역
struct MyPageFooterView: View {
    @Environment(\.openURL) private var openURL
    @State private var isShowingMailFallback = false

    var body: some View {
        HStack(spacing: Layout.spacing) {
            NavigationLink {
                PolicyDocumentView(title: "이용약관", document: .termsOfService)
            } label: {
                Text("이용약관")
            }

            NavigationLink {
                PolicyDocumentView(title: "개인정보처리방침", document: .privacyPolicy)
            } label: {
                Text("개인정보 처리방침")
            }

            Button("문의하기", action: openSupportMail)
            Text("App version \(Self.appVersion)")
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
