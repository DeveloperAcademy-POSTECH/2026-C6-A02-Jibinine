//
//  BookDescriptionView.swift
//  BookPizza
//

import SwiftUI

/// 축약과 전체 표시를 지원하는 책 소개 영역
struct BookDescriptionView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    let summary: String

    /// 책 소개 확장 상태
    @State private var isExpanded = false
    /// 전체보기 노출 판단용 전체 문장 높이
    @State private var fullTextHeight: CGFloat = 0
    /// 전체보기 노출 판단용 3줄 제한 높이
    @State private var collapsedTextHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
            Text("책 소개")
                .font(Font.Pretendard.title2)
                .foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityLabel(voiceOver("books.details.description", "책 소개"))

            VStack(alignment: .trailing, spacing: Layout.contentSpacing) {
                summaryText
                    .lineLimit(isExpanded ? nil : Layout.collapsedLineLimit)
                    .background {
                        textHeightMeasurements
                    }

                if isExpanded || isSummaryTruncated {
                    Button(isExpanded ? String(localized: "접기") : String(localized: "전체보기")) {
                        isExpanded.toggle()
                    }
                    .font(Font.Pretendard.label)
                    .foregroundStyle(Color.textAccent)
                    .buttonStyle(.plain)
                    .accessibilityLabel(isExpanded
                        ? voiceOver("books.details.description.collapse", "책 소개 접기")
                        : voiceOver("books.details.description.expand", "책 소개 전체보기"))
                }
            }
            .padding(.horizontal, Layout.horizontalPadding)
            .padding(.vertical, Layout.verticalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Color.surfaceCard,
                in: .rect(cornerRadius: Layout.cornerRadius)
            )
        }
        .onChange(of: summary) {
            isExpanded = false
        }
    }
}

private extension BookDescriptionView {
    /// 전체 문장과 3줄 제한 높이 비교 결과
    var isSummaryTruncated: Bool {
        fullTextHeight > collapsedTextHeight + Layout.measurementTolerance
    }

    /// 축약·전체 상태의 공통 책 소개 표현
    var summaryText: some View {
        Text(summary)
            .font(Font.Pretendard.caption)
            .foregroundStyle(Color.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 화면 너비 변경을 반영한 전체 문장과 3줄 제한 높이 측정
    var textHeightMeasurements: some View {
        ZStack {
            summaryText
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { height in
                    fullTextHeight = height
                }

            summaryText
                .lineLimit(Layout.collapsedLineLimit)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { height in
                    collapsedTextHeight = height
                }
        }
        .hidden()
        .accessibilityHidden(true)
    }

    enum Layout {
        static let sectionSpacing: CGFloat = 12
        static let contentSpacing: CGFloat = 8
        static let horizontalPadding: CGFloat = 20
        static let verticalPadding: CGFloat = 16
        static let cornerRadius: CGFloat = 16
        static let collapsedLineLimit = 3
        static let measurementTolerance: CGFloat = 0.5
    }
}

#Preview {
    BookDescriptionView(summary: Book.mock.summary)
        .padding(32)
        .background(Color.surfaceCanvas)
}
