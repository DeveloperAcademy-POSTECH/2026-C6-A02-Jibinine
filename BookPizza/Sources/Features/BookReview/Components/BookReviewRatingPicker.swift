//
//  BookReviewRatingPicker.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/20/26.
//

import SwiftUI

/// 별의 왼쪽 절반은 0.5점, 오른쪽 절반은 1점 단위로 선택한다.
struct BookReviewRatingPicker: View {
    let rating: Double?
    let onSelectRating: (Double) -> Void

    var body: some View {
        // 책장에서 사용하는 별점 표시를 재사용하고, 반 별점 입력 영역만 덧붙인다.
        StarRatingView(rating: rating, starSize: 36, spacing: 8)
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
