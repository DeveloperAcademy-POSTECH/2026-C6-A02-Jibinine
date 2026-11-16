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
    @Environment(\.appWindowLayout) private var windowLayout
    /// 화면 큰 제목 (예: "이용약관")
    let title: String
    var spokenTitle: String? = nil
    let document: PolicyDocument

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.titleSpacing) {
            Text(title)
                .font(Font.Pretendard.display)
                .tracking(Layout.displayTracking)
                .foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityLabel(spokenTitle ?? title)

            PolicyDocumentBox(document: document)
        }
        .padding(.horizontal, windowLayout.horizontalPadding)
        .padding(.top, windowLayout.contentTopPadding(iPad: 24))
        .padding(.bottom, Layout.bottomPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.surfaceCanvas)
        // 뒤로가기를 본문 좌우 여백에 맞춘 상단 줄
        .navigationHeader()
    }
}

private extension PolicyDocumentView {
    enum Layout {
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
