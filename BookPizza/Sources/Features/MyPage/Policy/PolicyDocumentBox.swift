//
//  PolicyDocumentBox.swift
//  BookPizza
//
//  Created by kosoobin on 10/23/26.
//

import SwiftUI

/// 정책 문서를 회색 박스 안에서 스크롤해 보여주는 뷰
/// - 탈퇴 안내 화면, 이용약관, 개인정보 처리방침에서 공통 사용
struct PolicyDocumentBox: View {
    let document: PolicyDocument

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
                Text(document.title)
                    .font(Font.Pretendard.title2)
                    .foregroundStyle(Color.textPrimary)

                policyText(document.introduction)

                ForEach(document.sections) { section in
                    VStack(alignment: .leading, spacing: Layout.sectionTitleSpacing) {
                        Text(section.title)
                            .font(Font.Pretendard.headline)
                            .foregroundStyle(Color.textPrimary)

                        policyText(section.body)
                    }
                }
            }
            .padding(Layout.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled) // 이메일 주소 등을 복사할 수 있게
        }
        .background(Color.surfaceInput, in: .rect(cornerRadius: Layout.cornerRadius))
    }

    private func policyText(_ text: String) -> some View {
        Text(text)
            .font(Font.Pretendard.body)
            .lineSpacing(Layout.bodyLineSpacing)
            .foregroundStyle(Color.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private extension PolicyDocumentBox {
    enum Layout {
        static let padding: CGFloat = 20
        static let cornerRadius: CGFloat = 16
        /// 정책 항목 사이
        static let sectionSpacing: CGFloat = 24
        /// 항목 제목과 내용 사이
        static let sectionTitleSpacing: CGFloat = 8
        /// Body 줄 높이 20pt (폰트 16pt + 4)
        static let bodyLineSpacing: CGFloat = 4
    }
}

#Preview {
    PolicyDocumentBox(document: .accountDeletion)
        .padding(32)
        .background(Color.surfaceCanvas)
}
