//
//  Review.swift
//  BookPizza
//
//  Created by kosoobin on 10/2/26.
//

import Foundation

/// 완독 후 남기는 책 리뷰 (별점 + 한줄평)
nonisolated struct Review: Identifiable, Codable, Hashable {
    /// 별점 범위와 단위 (0.5점 단위)
    static let ratingRange: ClosedRange<Double> = 0.0...5.0
    static let ratingStep: Double = 0.5

    let id: String
    /// 작성자 → AppUser
    let userId: String
    /// → Book
    let bookId: String
    /// 어느 방에서 완독하고 쓴 리뷰인지 → Room (방 화면의 리뷰 작성 여부 판단용)
    let roomId: String?
    var rating: Double
    /// 한줄평
    var content: String
    let createdAt: Date
    /// 작성 당시 작성자 닉네임 (책 상세에서 작성자를 따로 조회하지 않도록 함께 저장)
    /// - 이 필드가 생기기 전 리뷰는 nil → 기존처럼 users에서 조회
    /// - 닉네임을 바꾸면 Cloud Function이 함께 갱신
    var authorNickname: String? = nil
}
