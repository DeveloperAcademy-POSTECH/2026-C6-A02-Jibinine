//
//  PolicyDocumentView.swift
//  BookPizza
//
//  Created by kosoobin on 10/23/26.
//

import SwiftUI

/// 이용약관 / 개인정보 처리방침 화면 (마이페이지 하단 링크 → 이동)
/// - 큰 제목 + 회색 박스 안에서 스크롤되는 문서
struct PolicyDocumentView: View {
    /// 화면 큰 제목 (예: "이용약관")
    let title: String
    let document: PolicyDocument

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.titleSpacing) {
            Text(title)
                .font(Font.Pretendard.display)
                .tracking(Layout.displayTracking)
                .foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)

            PolicyDocumentBox(document: document)
        }
        .padding(.horizontal, Layout.horizontalPadding)
        .padding(.top, Layout.topPadding)
        .padding(.bottom, Layout.bottomPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.surfaceCanvas)
    }
}

private extension PolicyDocumentView {
    enum Layout {
        static var horizontalPadding: CGFloat { AppLayout.horizontalPadding }
        static var topPadding: CGFloat { AppLayout.contentTopPadding(iPad: 24) }
        static let bottomPadding: CGFloat = 12
        static let titleSpacing: CGFloat = 32
        static let displayTracking: CGFloat = -0.56
    }
}

#Preview("이용약관") {
    NavigationStack {
        PolicyDocumentView(title: "이용약관", document: .termsOfService)
    }
}

#Preview("개인정보 처리방침") {
    NavigationStack {
        PolicyDocumentView(title: "개인정보 처리방침", document: .privacyPolicy)
    }
}
