//
//  BookDetailViewModel.swift
//  BookPizza
//

import Foundation
import Observation

@MainActor
@Observable
final class BookDetailViewModel {
    /// 리뷰와 사용자 정보 조회 상태
    enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case failed
    }

    /// 리뷰와 작성자 닉네임의 화면 표시용 조합
    struct ReviewItem: Identifiable, Equatable {
        let review: Review
        let authorNickname: String?

        var id: Review.ID { review.id }
    }

    // MARK: - 화면 데이터

    let book: Book
    /// 백엔드 집계 연결 전 선택적 주입값
    let completedReadingCount: Int?

    private(set) var loadState: LoadState = .idle
    private(set) var reviewItems: [ReviewItem] = []

    /// 인증이 필요한 리뷰 서비스를 사용하지 않는 Guest 상세 여부
    var isGuest: Bool {
        reviewService == nil || userService == nil
    }

    /// 전체 리뷰 기준 평균 별점
    var averageRating: Double? {
        guard !reviewItems.isEmpty else { return nil }

        let total = reviewItems.reduce(0.0) { partialResult, item in
            partialResult + item.review.rating
        }
        return total / Double(reviewItems.count)
    }

    /// 상세 화면에 표시할 리뷰 수
    var reviewCount: Int {
        reviewItems.count
    }

    // MARK: - 의존성

    private let reviewService: (any ReviewService)?
    private let userService: (any UserService)?
    /// 같은 상세 화면에서 넘겨 보는 책끼리 공유하는 작성자 닉네임
    private let nicknameCache: ReviewerNicknameCache

    init(
        book: Book,
        reviewService: any ReviewService,
        userService: any UserService,
        completedReadingCount: Int? = nil,
        nicknameCache: ReviewerNicknameCache? = nil
    ) {
        self.book = book
        self.reviewService = reviewService
        self.userService = userService
        self.completedReadingCount = completedReadingCount
        self.nicknameCache = nicknameCache ?? ReviewerNicknameCache()
    }

    /// Guest 상세는 책 정보만 사용하고 인증이 필요한 리뷰·사용자 조회는 수행하지 않습니다.
    init(book: Book, completedReadingCount: Int? = nil) {
        self.book = book
        reviewService = nil
        userService = nil
        self.completedReadingCount = completedReadingCount
        nicknameCache = ReviewerNicknameCache()
    }

    // MARK: - 조회

    /// 최초 진입 시 중복 조회 차단
    func loadIfNeeded() async {
        guard loadState == .idle else { return }
        await load()
    }

    /// 상세 데이터 조회 실패 후 재시도
    func retryLoading() async {
        await load()
    }

    /// 리뷰와 작성자 정보를 구성합니다.
    private func load() async {
        guard let reviewService, let userService else {
            reviewItems = []
            loadState = .loaded
            return
        }

        loadState = .loading

        do {
            let fetchedReviews = try await PerformanceSignpost.measureLoading("BookDetail.ReviewsFetch") {
                try await reviewService.fetchReviews(bookId: book.id)
            }

            // 리뷰에 저장된 닉네임을 먼저 쓰고, 닉네임이 없는 기존 리뷰의 작성자만 조회
            // 다른 책에서 이미 받은 작성자도 다시 조회하지 않는다 (모두 알고 있으면 요청 생략)
            let missingReviewerIDs = Array(Set(
                fetchedReviews.filter { $0.authorNickname == nil }.map(\.userId)
            ))
            .filter { nicknameCache.nickname(for: $0) == nil }
            if !missingReviewerIDs.isEmpty {
                let reviewers = try await PerformanceSignpost.measureLoading("BookDetail.ReviewersFetch") {
                    try await userService.fetchUsers(ids: missingReviewerIDs)
                }
                nicknameCache.store(reviewers)
            }

            reviewItems = fetchedReviews.map { review in
                ReviewItem(
                    review: review,
                    authorNickname: review.authorNickname ?? nicknameCache.nickname(for: review.userId)
                )
            }
            loadState = .loaded
        } catch {
            reviewItems = []
            loadState = .failed
        }
    }
}

/// 상세 화면이 열려 있는 동안 리뷰 작성자 닉네임을 보관
/// - 여러 책을 넘겨 봐도 같은 작성자를 반복 조회하지 않도록 상세 화면 단위로 공유
@MainActor
final class ReviewerNicknameCache {
    private var nicknames: [AppUser.ID: String] = [:]

    func nickname(for userID: AppUser.ID) -> String? {
        nicknames[userID]
    }

    func store(_ users: [AppUser]) {
        for user in users {
            nicknames[user.id] = user.nickname
        }
    }
}
