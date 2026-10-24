//
//  MyReviewCardView.swift
//  BookPizza
//
//  Created by kosoobin on 10/17/26.
//

import SwiftUI

/// 내가 쓴 리뷰 카드 (책 제목 · 저자 · 별점 [+ 리뷰 내용])
/// - 책 상세의 BookReviewCardView는 "작성자 닉네임" 기준이라 따로 만듦
struct MyReviewCardView: View {
    enum Style {
        /// 마이페이지: 리뷰 내용 없이 책 정보 + 별점만
        case compact
        /// 리뷰 전체보기: 책 제목을 강조색으로 + 리뷰 내용까지
        case full
    }

    let item: MyPageViewModel.ReviewItem
    var style: Style = .compact

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.contentSpacing) {
            VStack(alignment: .leading, spacing: Layout.summarySpacing) {
                bookInformation
                ratingRow
            }

            if style == .full {
                Text(item.review.content)
                    .font(Font.Pretendard.body)
                    .lineSpacing(Layout.bodyLineSpacing)
                    .foregroundStyle(Color.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .analyticsMask()
            }
        }
        .padding(Layout.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surfaceCard, in: .rect(cornerRadius: Layout.cornerRadius))
        .accessibilityElement(children: .combine)
    }

    /// 책 제목 + 저자 (책 정보를 못 찾으면 대체 문구)
    private var bookInformation: some View {
        VStack(alignment: .leading, spacing: Layout.bookInformationSpacing) {
            Text(item.book?.title ?? "알 수 없는 책")
                .font(Font.Pretendard.label)
                .foregroundStyle(style == .full ? Color.textAccent : Color.textPrimary)
                .lineLimit(1)

            if let author = item.book?.author {
                Text(author)
                    .font(Font.Pretendard.caption3)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(1)
            }
        }
    }

    private var ratingRow: some View {
        HStack(spacing: Layout.ratingSpacing) {
            StarRatingView(
                rating: item.review.rating,
                starSize: Layout.starSize,
                spacing: Layout.starSpacing
            )

            Text(formattedRating)
                .font(Font.Pretendard.caption3)
                .foregroundStyle(Color.textSecondary)
                .accessibilityHidden(true) // 별점은 StarRatingView가 읽어줌
        }
    }

    /// 0.5점 단위 별점을 "4.0"처럼 소수 한 자리로
    private var formattedRating: String {
        item.review.rating.formatted(.number.precision(.fractionLength(1)))
    }
}

private extension MyReviewCardView {
    enum Layout {
        /// 요약(책 정보 + 별점)과 리뷰 내용 사이
        static let contentSpacing: CGFloat = 20
        /// 책 정보와 별점 사이
        static let summarySpacing: CGFloat = 8
        static let bookInformationSpacing: CGFloat = 2
        static let ratingSpacing: CGFloat = 4
        static let starSize: CGFloat = 12
        static let starSpacing: CGFloat = 1.5
        /// Body 줄 높이 20pt (폰트 16pt + 4)
        static let bodyLineSpacing: CGFloat = 4
        static let padding: CGFloat = 20
        static let cornerRadius: CGFloat = 16
    }
}

#Preview {
    let item = MyPageViewModel.ReviewItem(review: .mock, book: .mock)
    let missingBookItem = MyPageViewModel.ReviewItem(review: .mock, book: nil)

    VStack(spacing: 16) {
        HStack(spacing: 16) {
            MyReviewCardView(item: item)
            MyReviewCardView(item: missingBookItem)
        }
        MyReviewCardView(item: item, style: .full)
    }
    .padding(32)
    .background(Color.surfaceCanvas)
}
