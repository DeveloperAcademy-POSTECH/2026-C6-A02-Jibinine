//
//  BookReviewRatingPicker.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/20/26.
//

import SwiftUI

/// 별의 왼쪽 절반은 0.5점, 오른쪽 절반은 1점 단위로 선택한다.
struct BookReviewRatingPicker: View {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.voiceOverLocalization) private var voiceOver

    let rating: Double?
    let onSelectRating: (Double) -> Void

    var body: some View {
        // 책장에서 사용하는 별점 표시를 재사용하고, 반 별점 입력 영역만 덧붙인다.
        // - 입력 영역(18×36 버튼)이 별 위치에 맞춰 겹쳐 있어서, 글자 크기를 키워도 별 크기는 고정한다
        StarRatingView(rating: rating, starSize: 36, spacing: 8, scalesWithText: false)
            .overlay {
                HStack(spacing: 8) {
                    ForEach(0..<5, id: \.self) { star in
                        HStack(spacing: 0) {
                            ratingButton(Double(star) + Review.ratingStep)
                            ratingButton(Double(star + 1))
                        }
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(voiceOver("books.rating.label", "별점"))
            .accessibilityValue(accessibilityRatingValue)
            .accessibilityAdjustableAction(adjustRating)
    }

    private var accessibilityRatingValue: String {
        guard let rating else { return voiceOver("books.reviewForm.ratingUnselected", "선택 안 됨") }
        let formattedRating = rating.formatted(.number.precision(.fractionLength(0...1)).locale(voiceOver.locale))
        return voiceOver("books.reviewForm.ratingValue", "\(formattedRating)점")
    }

    private func adjustRating(_ direction: AccessibilityAdjustmentDirection) {
        guard isEnabled else { return }

        let currentRating = rating ?? 0
        let nextRating: Double
        switch direction {
        case .increment:
            nextRating = currentRating + Review.ratingStep
        case .decrement:
            nextRating = currentRating - Review.ratingStep
        @unknown default:
            return
        }

        guard (Review.ratingStep...Review.ratingRange.upperBound).contains(nextRating) else { return }
        onSelectRating(nextRating)
    }

    private func ratingButton(_ value: Double) -> some View {
        Button {
            onSelectRating(value)
        } label: {
            Color.clear
                .frame(width: 18, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
