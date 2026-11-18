//
//  BookReviewCardView.swift
//  BookPizza
//

import SwiftUI

/// 작성자·별점·한줄평으로 구성된 리뷰 표시 카드
struct BookReviewCardView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let review: Review
    let authorNickname: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.contentSpacing) {
            // 접근성 글자 크기에서는 닉네임과 별점이 한 줄에 안 들어가서 위아래로 쌓는다
            let metadataLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(spacing: Layout.metadataSpacing))

            metadataLayout {
                Text(authorNickname ?? String(localized: "알 수 없음"))
                    .font(Font.Pretendard.label)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)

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
        let rating = review.rating.formatted(.number.precision(.fractionLength(1)).locale(voiceOver.locale))
        let nickname = authorNickname ?? voiceOver("books.reviews.unknownReviewer", "알 수 없음")
        let summary = voiceOver("books.reviews.card", "작성자 \(nickname). 별점 \(rating)점")
        let content = review.content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else { return summary }
        return summary + ". " + voiceOver("books.reviews.cardComment", "한줄평 \(content)")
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
