//
//  FirestoreReviewService.swift
//  BookPizza
//
//  Created by kosoobin on 10/5/26.
//

import Foundation
import FirebaseFirestore

/// Firestore로 동작하는 ReviewService
nonisolated struct FirestoreReviewService: ReviewService {
    private var reviews: CollectionReference {
        Firestore.firestore().collection(FirestoreCollection.reviews)
    }

    func fetchReviews(bookId: String) async throws -> [Review] {
        // 정렬은 앱에서 처리 (where + orderBy를 같이 쓰면 Firestore 복합 색인을 따로 만들어야 함)
        try await reviews
            .whereField("bookId", isEqualTo: bookId)
            .fetchModels(Review.self)
            .sorted { $0.createdAt > $1.createdAt }
    }

    func fetchReviews(userId: String) async throws -> [Review] {
        try await reviews
            .whereField("userId", isEqualTo: userId)
            .fetchModels(Review.self)
            .sorted { $0.createdAt > $1.createdAt }
    }

    func createReview(_ review: Review) async throws {
        try await reviews.document(review.id).saveModel(review)
    }

    func deleteReviews(userId: String) async throws {
        let documents = try await reviews
            .whereField("userId", isEqualTo: userId)
            .getDocuments()
            .documents

        // batch 한 번에 최대 500개까지 → 500개씩 나눠서 삭제
        for start in stride(from: 0, to: documents.count, by: 500) {
            let batch = Firestore.firestore().batch()
            for document in documents[start..<min(start + 500, documents.count)] {
                batch.deleteDocument(document.reference)
            }
            try await batch.commit()
        }
    }
}
