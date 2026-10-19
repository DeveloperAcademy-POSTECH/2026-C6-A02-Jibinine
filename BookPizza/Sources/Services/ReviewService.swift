//
//  ReviewService.swift
//  BookPizza
//
//  Created by kosoobin on 10/5/26.
//

import Foundation

/// 리뷰 데이터 접근 (reviews 컬렉션)
nonisolated protocol ReviewService: Sendable {
    /// 책 상세: 사용자 리뷰 (평균 별점, 평가 수도 여기서 계산)
    func fetchReviews(bookId: String) async throws -> [Review]

    /// 마이페이지: 내가 쓴 리뷰
    func fetchReviews(userId: String) async throws -> [Review]

    /// 완독 직후: 별점 + 한줄평 남기기
    func createReview(_ review: Review) async throws

    /// 회원 탈퇴: 이 사용자가 쓴 리뷰를 모두 삭제 (애플 정책: 다른 사람에게 공개된 콘텐츠도 함께 삭제)
    func deleteReviews(userId: String) async throws
}
