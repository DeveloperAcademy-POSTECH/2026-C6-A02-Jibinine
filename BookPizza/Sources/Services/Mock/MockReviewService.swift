//
//  MockReviewService.swift
//  BookPizza
//
//  Created by kosoobin on 10/5/26.
//

import Foundation

/// 목업 데이터로 동작하는 ReviewService. 앱 실행 중에는 변경 사항이 메모리에 유지됨
actor MockReviewService: ReviewService {
    private var reviews: [Review]

    init(reviews: [Review] = Review.mocks) {
        self.reviews = reviews
    }

    func fetchReviews(bookId: String) async throws -> [Review] {
        reviews
            .filter { $0.bookId == bookId }
            .sorted { $0.createdAt > $1.createdAt }
    }

    func fetchReviews(userId: String) async throws -> [Review] {
        reviews
            .filter { $0.userId == userId }
            .sorted { $0.createdAt > $1.createdAt }
    }

    func createReview(_ review: Review) async throws {
        reviews.append(review)
    }

    func deleteReviews(userId: String) async throws {
        reviews.removeAll { $0.userId == userId }
    }
}
