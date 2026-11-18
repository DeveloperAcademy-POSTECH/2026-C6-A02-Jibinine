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
            PolicyDocumentContent(document: document)
                .padding(PolicyDocumentLayout.padding)
        }
        .background(Color.surfaceInput, in: .rect(cornerRadius: PolicyDocumentLayout.cornerRadius))
    }
}

/// 정책 문서 본문 (제목 + 머리말 + 항목들). 스크롤·배경은 쓰는 쪽에서 정한다
/// - PolicyDocumentBox(회색 박스), PolicyDocumentSheet(가입 동의 화면의 시트)에서 공통 사용
struct PolicyDocumentContent: View {
    let document: PolicyDocument
    /// 시트처럼 위쪽 바에 제목이 따로 있으면 false
    var showsTitle = true

    var body: some View {
        VStack(alignment: .leading, spacing: PolicyDocumentLayout.sectionSpacing) {
            if showsTitle {
                Text(document.title)
                    .font(Font.Pretendard.title2)
                    .foregroundStyle(Color.textPrimary)
                    .accessibilityAddTraits(.isHeader)
            }

            policyText(document.introduction)

            ForEach(document.sections) { section in
                VStack(alignment: .leading, spacing: PolicyDocumentLayout.sectionTitleSpacing) {
                    Text(section.title)
                        .font(Font.Pretendard.headline)
                        .foregroundStyle(Color.textPrimary)
                        // 긴 문서에서 로터 "머리말"로 항목(제1조, 수집 항목 등) 사이를 바로 이동할 수 있게
                        .accessibilityAddTraits(.isHeader)

                    policyText(section.body)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled) // 이메일 주소 등을 복사할 수 있게
    }

    private func policyText(_ text: LocalizedStringResource) -> some View {
        Text(text)
            .font(Font.Pretendard.body)
            .lineSpacing(PolicyDocumentLayout.bodyLineSpacing)
            .foregroundStyle(Color.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// 정책 문서 박스·본문 공통 치수 (SwiftUI의 Layout 프로토콜과 이름이 겹치지 않게 따로 이름 붙임)
private enum PolicyDocumentLayout {
    static let padding: CGFloat = 20
    static let cornerRadius: CGFloat = 16
    /// 정책 항목 사이
    static let sectionSpacing: CGFloat = 24
    /// 항목 제목과 내용 사이
    static let sectionTitleSpacing: CGFloat = 8
    /// Body 줄 높이 20pt (폰트 16pt + 4)
    static let bodyLineSpacing: CGFloat = 4
}

#Preview {
    PolicyDocumentBox(document: .accountDeletion)
        .padding(32)
        .background(Color.surfaceCanvas)
}
