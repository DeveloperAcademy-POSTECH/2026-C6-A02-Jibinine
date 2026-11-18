//
//  BookReviewViewModel.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/20/26.
//

import Foundation
import Observation

/// 책 리뷰 입력·저장과 현재 사용자의 완독·기존 리뷰 확인을 관리한다.
@MainActor
@Observable
final class BookReviewViewModel {
    private(set) var rating: Double?
    var content: String
    private(set) var isSubmitting = false
    private(set) var completedReview: Review?
    private(set) var feedback: Feedback?

    let roomId: String
    private let bookId: String
    private let userId: String
    private let roomService: any RoomService
    private let reviewService: any ReviewService
    /// 리뷰에 함께 저장할 작성자 닉네임 조회용 (없으면 닉네임 없이 저장)
    private let userService: (any UserService)?
    private let reviewId = UUID().uuidString

    enum Feedback {
        case failure(String)
        case alreadyReviewed(Review)

        var title: String {
            switch self {
            case .failure: String(localized: "리뷰를 저장하지 못했어요.")
            case .alreadyReviewed: String(localized: "이미 리뷰를 작성한 책이에요.")
            }
        }

        var message: String {
            switch self {
            case let .failure(message): message
            case .alreadyReviewed: String(localized: "기존 리뷰를 반영하고 방 상세로 돌아갈게요.")
            }
        }
    }

    /// 한줄평은 선택 입력이며, 별점을 선택하면 완료할 수 있다.
    var canComplete: Bool { rating != nil && !isSubmitting && completedReview == nil }

    init(
        roomId: String,
        bookId: String,
        userId: String,
        roomService: any RoomService,
        reviewService: any ReviewService,
        userService: (any UserService)? = nil,
        rating: Double? = nil,
        content: String = ""
    ) {
        self.roomId = roomId
        self.bookId = bookId
        self.userId = userId
        self.roomService = roomService
        self.reviewService = reviewService
        self.userService = userService
        self.rating = rating.flatMap { Self.isValidRating($0) ? $0 : nil }
        self.content = content
    }

    func selectRating(_ rating: Double) {
        guard !isSubmitting, completedReview == nil, Self.isValidRating(rating) else { return }
        self.rating = rating
    }

    func submit() async -> Review? {
        guard canComplete, let rating else { return nil }
        let submittedContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        isSubmitting = true
        feedback = nil
        defer { isSubmitting = false }

        do {
            guard !roomId.isEmpty, !bookId.isEmpty, !userId.isEmpty else {
                feedback = .failure(String(localized: "사용자와 책 정보를 확인한 뒤 다시 시도해 주세요."))
                return nil
            }
            async let roomResult = roomService.fetchRoom(id: roomId)
            async let participantsResult = roomService.fetchParticipants(roomId: roomId)
            async let reviewsResult = reviewService.fetchReviews(bookId: bookId)
            // 방·참여자 확인과 함께 조회해 저장 시간을 늘리지 않는다
            async let nicknameResult = authorNickname()
            let (room, participants, reviews) = try await (roomResult, participantsResult, reviewsResult)
            try Task.checkCancellation()
            guard room.id == roomId, room.bookId == bookId,
                  let participant = participants.first(where: { $0.roomId == roomId && $0.userId == userId }) else {
                feedback = .failure(String(localized: "방 참여 정보와 책 정보를 확인한 뒤 다시 시도해 주세요."))
                return nil
            }

            // 방이 달라도 같은 사용자가 같은 책에 쓴 리뷰가 있으면 추가로 저장하지 않는다.
            if let existing = reviews.first(where: { $0.userId == userId && $0.bookId == bookId }) {
                completedReview = existing
                feedback = .alreadyReviewed(existing)
                return nil
            }
            guard participant.finishedAt != nil else {
                feedback = .failure(String(localized: "완독한 책에만 리뷰를 남길 수 있어요. 방에서 내 완독 상태를 확인해 주세요."))
                return nil
            }

            let review = Review(
                id: reviewId, userId: userId, bookId: bookId, roomId: roomId,
                rating: rating, content: submittedContent, createdAt: .now,
                authorNickname: await nicknameResult
            )
            // TODO: 실제 Firebase 연결 시 여러 기기 사이의 중복 방지는 공용 Service에서도 보장해야 한다.
            try await reviewService.createReview(review)
            // 저장이 끝난 뒤에는 조회 실패나 화면 취소로 성공을 되돌리지 않는다.
            completedReview = review
            return review
        } catch is CancellationError {
            return nil
        } catch {
            feedback = .failure(String(localized: "입력 내용은 유지돼요. 잠시 후 다시 시도해 주세요."))
            return nil
        }
    }

    /// 리뷰에 함께 저장할 현재 닉네임. 조회에 실패해도 리뷰 저장은 막지 않는다.
    private func authorNickname() async -> String? {
        guard let userService else { return nil }
        return try? await userService.fetchUser(id: userId).nickname
    }

    func dismissFeedback() {
        feedback = nil
    }

    private static func isValidRating(_ rating: Double) -> Bool {
        // 저장 모델은 0점도 허용하지만 작성 화면의 확정 정책은 0.5~5점이다.
        rating.isFinite
            && (Review.ratingStep...Review.ratingRange.upperBound).contains(rating)
            && rating.truncatingRemainder(dividingBy: Review.ratingStep) == 0
    }
}
