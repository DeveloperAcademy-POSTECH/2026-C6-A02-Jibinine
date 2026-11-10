//
//  BookReviewCardView.swift
//  BookPizza
//

import SwiftUI

/// 작성자·별점·한줄평으로 구성된 리뷰 표시 카드
struct BookReviewCardView: View {
    let review: Review
    let authorNickname: String

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.contentSpacing) {
            HStack(spacing: Layout.metadataSpacing) {
                Text(authorNickname)
                    .font(Font.Pretendard.label)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(1)

                HStack(spacing: Layout.ratingSpacing) {
                    StarRatingView(
                        rating: review.rating,
                        starSize: Layout.starSize,
                        spacing: Layout.starSpacing
                    )

                    Text(formattedRating)
                        .font(Font.Pretendard.caption3)
                        .foregroundStyle(Color.textSecondary)
                }

                Spacer(minLength: 0)
            }

            Text(review.content)
                .font(Font.Pretendard.body)
                .foregroundStyle(Color.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Layout.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color.surfaceCard,
            in: .rect(cornerRadius: Layout.cornerRadius)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(reviewAccessibilityLabel)
    }
}

private extension BookReviewCardView {
    var reviewAccessibilityLabel: String {
        let summary = "작성자 \(authorNickname). 별점 \(formattedRating)점"
        let content = review.content.trimmingCharacters(in: .whitespacesAndNewlines)
        return content.isEmpty ? summary : "\(summary). 한줄평 \(content)"
    }

    /// 모델의 0.5점 단위를 한 자리 소수로 표현한 별점 문자열
    var formattedRating: String {
        review.rating.formatted(.number.precision(.fractionLength(1)))
    }

    enum Layout {
        static let contentSpacing: CGFloat = 12
        static let metadataSpacing: CGFloat = 8
        static let ratingSpacing: CGFloat = 4
        static let starSpacing: CGFloat = 1.5
        static let starSize: CGFloat = 12
        static let padding: CGFloat = 20
        static let cornerRadius: CGFloat = 16
    }
}

#Preview {
    BookReviewCardView(
        review: .mock,
        authorNickname: AppUser.mocks.first(where: { $0.id == Review.mock.userId })?.nickname
            ?? "알 수 없음"
    )
    .padding(32)
    .background(Color.surfaceCanvas)
}
