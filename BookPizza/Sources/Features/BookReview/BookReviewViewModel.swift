//
//  BookReviewViewModel.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/20/26.
//

import Foundation
import Observation

/// 책 리뷰 작성 중인 입력 상태. 저장과 작성 자격 확인은 다음 단계에서 Service로 연결한다.
@MainActor
@Observable
final class BookReviewViewModel {
    private(set) var rating: Double?
    var content: String

    /// 한줄평은 선택 입력이며, 별점을 선택하면 완료할 수 있다.
    var canComplete: Bool { rating != nil }

    init(rating: Double? = nil, content: String = "") {
        self.rating = rating.flatMap { Self.isValidRating($0) ? $0 : nil }
        self.content = content
    }

    func selectRating(_ rating: Double) {
        guard Self.isValidRating(rating) else { return }
        self.rating = rating
    }

    private static func isValidRating(_ rating: Double) -> Bool {
        // 저장 모델은 0점도 허용하지만 작성 화면의 확정 정책은 0.5~5점이다.
        rating.isFinite
            && (Review.ratingStep...Review.ratingRange.upperBound).contains(rating)
            && rating.truncatingRemainder(dividingBy: Review.ratingStep) == 0
    }
}
