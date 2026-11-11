//
//  StarRatingView.swift
//  BookPizza
//

import SwiftUI

/// 0.5점 단위의 별점 시각화
struct StarRatingView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    let rating: Double?
    private let starSize: CGFloat
    private let spacing: CGFloat

    /// 사용 위치별 별 크기와 간격 구성
    init(
        rating: Double?,
        starSize: CGFloat = Layout.defaultStarSize,
        spacing: CGFloat = Layout.defaultSpacing
    ) {
        self.rating = rating
        self.starSize = starSize
        self.spacing = spacing
    }

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(0..<Layout.starCount, id: \.self) { index in
                Image(starAssetName(at: index))
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(Color.iconAccent)
                    .frame(width: starSize, height: starSize)
            }
        }
        .accessibilityLabel(accessibilityDescription)
    }
}

private extension StarRatingView {
    /// 평균 별점을 가장 가까운 0.5점 단위로 표현한 에셋 선택
    func starAssetName(at index: Int) -> String {
        let remainingRating = displayedRating - Double(index)

        if remainingRating >= 1 {
            return "star-fill"
        }

        if remainingRating >= Review.ratingStep {
            return "star-half"
        }

        return "star"
    }

    /// 모델의 별점 범위와 단위를 적용한 표시값
    var displayedRating: Double {
        let clampedRating = min(
            max(rating ?? 0, Review.ratingRange.lowerBound),
            Review.ratingRange.upperBound
        )
        return (clampedRating / Review.ratingStep).rounded() * Review.ratingStep
    }

    var accessibilityDescription: String {
        guard let rating else { return voiceOver("books.rating.unrated", "별점 없음") }
        let formattedRating = rating.formatted(.number.precision(.fractionLength(1)).locale(voiceOver.locale))
        return voiceOver("books.rating.outOfFive", "5점 만점에 \(formattedRating)점")
    }
}

private extension StarRatingView {
    enum Layout {
        static let defaultSpacing: CGFloat = 2.5
        static let starCount = 5
        static let defaultStarSize: CGFloat = 20
    }
}

#Preview {
    StarRatingView(rating: 4.5)
        .padding()
}
