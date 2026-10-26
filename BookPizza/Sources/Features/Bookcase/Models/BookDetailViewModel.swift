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
        let authorNickname: String

        var id: Review.ID { review.id }
    }

    // MARK: - 화면 데이터

    let book: Book
    /// 백엔드 집계 연결 전 선택적 주입값
    let completedReadingCount: Int?

    private(set) var loadState: LoadState = .idle
    private(set) var reviewItems: [ReviewItem] = []
    private(set) var isWishlisted = false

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

    private let userID: AppUser.ID?
    private let reviewService: (any ReviewService)?
    private let userService: (any UserService)?

    init(
        book: Book,
        userID: AppUser.ID,
        reviewService: any ReviewService,
        userService: any UserService,
        completedReadingCount: Int? = nil
    ) {
        self.book = book
        self.userID = userID
        self.reviewService = reviewService
        self.userService = userService
        self.completedReadingCount = completedReadingCount
    }

    /// Guest 상세는 책 정보만 사용하고 인증이 필요한 리뷰·사용자 조회는 수행하지 않습니다.
    init(book: Book, completedReadingCount: Int? = nil) {
        self.book = book
        userID = nil
        reviewService = nil
        userService = nil
        self.completedReadingCount = completedReadingCount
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

    /// 리뷰·작성자·현재 사용자 정보 구성
    private func load() async {
        guard let userID, let reviewService, let userService else {
            reviewItems = []
            isWishlisted = false
            loadState = .loaded
            return
        }

        loadState = .loading

        do {
            async let reviews = reviewService.fetchReviews(bookId: book.id)
            async let currentUser = userService.fetchUser(id: userID)
            let (fetchedReviews, fetchedCurrentUser) = try await (reviews, currentUser)

            let reviewerIDs = Array(Set(fetchedReviews.map(\.userId)))
            let reviewers = try await userService.fetchUsers(ids: reviewerIDs)
            let nicknameByUserID = Dictionary(
                uniqueKeysWithValues: reviewers.map { ($0.id, $0.nickname) }
            )

            reviewItems = fetchedReviews.map { review in
                ReviewItem(
                    review: review,
                    authorNickname: nicknameByUserID[review.userId] ?? "알 수 없음"
                )
            }
            isWishlisted = fetchedCurrentUser.wishlistBookIds.contains(book.id)
            loadState = .loaded
        } catch {
            reviewItems = []
            isWishlisted = false
            loadState = .failed
        }
    }
}
