//
//  BookDescriptionView.swift
//  BookPizza
//

import SwiftUI

/// 축약과 전체 표시를 지원하는 책 소개 영역
struct BookDescriptionView: View {
    let summary: String

    /// 책 소개 확장 상태
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
            Text("책 소개")
                .font(Font.Pretendard.title2)
                .foregroundStyle(Color.textPrimary)

            VStack(alignment: .trailing, spacing: Layout.contentSpacing) {
                if isExpanded {
                    summaryText
                } else {
                    summaryText
                        .lineLimit(Layout.collapsedLineLimit, reservesSpace: true)
                }

                Button(isExpanded ? "접기" : "전체보기") {
                    isExpanded.toggle()
                }
                .font(Font.Pretendard.label)
                .foregroundStyle(Color.textAccent)
                .buttonStyle(.plain)
                .accessibilityLabel(isExpanded ? "책 소개 접기" : "책 소개 전체보기")
            }
            .padding(.horizontal, Layout.horizontalPadding)
            .padding(.vertical, Layout.verticalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Color.surfaceCard,
                in: .rect(cornerRadius: Layout.cornerRadius)
            )
        }
    }
}

private extension BookDescriptionView {
    /// 축약·전체 상태의 공통 책 소개 표현
    var summaryText: some View {
        Text(summary)
            .font(Font.Pretendard.caption)
            .foregroundStyle(Color.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    enum Layout {
        static let sectionSpacing: CGFloat = 12
        static let contentSpacing: CGFloat = 8
        static let horizontalPadding: CGFloat = 20
        static let verticalPadding: CGFloat = 16
        static let cornerRadius: CGFloat = 16
        static let collapsedLineLimit = 3
    }
}

#Preview {
    BookDescriptionView(summary: Book.mock.summary)
        .padding(32)
        .background(Color.surfaceCanvas)
}
