//
//  StarRatingView.swift
//  BookPizza
//

import SwiftUI

/// 0.5점 단위의 별점 시각화
/// - 더 큰 텍스트: 별 크기·간격이 글자 크기(본문 기준) 비율만큼 같이 커진다
///   (별점 입력처럼 별 위치에 맞춰 터치 영역을 겹쳐 둔 곳은 scalesWithText: false로 고정)
struct StarRatingView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    let rating: Double?
    private let starSize: CGFloat
    private let spacing: CGFloat
    private let scalesWithText: Bool
    /// 글자 크기 비율 (기본 크기에서 1, 글자를 키우면 같이 커짐)
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1

    /// 사용 위치별 별 크기와 간격 구성
    init(
        rating: Double?,
        starSize: CGFloat = Layout.defaultStarSize,
        spacing: CGFloat = Layout.defaultSpacing,
        scalesWithText: Bool = true
    ) {
        self.rating = rating
        self.starSize = starSize
        self.spacing = spacing
        self.scalesWithText = scalesWithText
    }

    private var scale: CGFloat { scalesWithText ? textScale : 1 }

    var body: some View {
        HStack(spacing: spacing * scale) {
            ForEach(0..<Layout.starCount, id: \.self) { index in
                Image(starAssetName(at: index))
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(Color.iconAccent)
                    .frame(width: starSize * scale, height: starSize * scale)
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
