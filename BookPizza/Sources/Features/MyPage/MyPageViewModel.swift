//
//  MyPageViewModel.swift
//  BookPizza
//
//  Created by kosoobin on 10/17/26.
//

import Foundation
import Observation

/// 마이페이지 / 위시리스트 전체보기 / 리뷰 전체보기가 함께 쓰는 상태와 로직
@Observable
final class MyPageViewModel {
    /// 마이페이지에 미리 보여줄 리뷰 개수 (2열 × 2줄)
    static let previewReviewLimit = 4

    // 열거형으로 처리해서 isLoading = true와 isFailed = true가 동시에 켜지는 말이 안 되는 조합 안 생기게
    // enum은 항상 딱 하나의 상태만 가질 수 있음
    // Equatable: ==, !=로 비교하려면 필요
    enum LoadState: Equatable {
        case idle // 아직 한 번도 안 불러옴. 아직 시작 안 함
        case loading // 불러오는 중. 지금 요청이 나가 있음
        case loaded // 불러오기 성공
        case failed // 처음 불러오다 실패
    }

    /// 리뷰 + 그 리뷰의 책 정보 (리뷰 카드에 책 제목, 저자를 같이 보여주기 위해 묶음)
    struct ReviewItem: Identifiable, Hashable {
        let review: Review
        /// 책 정보를 못 찾으면 nil (삭제된 책 등)
        let book: Book?

        var id: Review.ID { review.id }
    }

    /// 화면 하단 토스트로 한 번 보여줄 안내
    struct Feedback: Identifiable, Equatable {
        enum Kind: Equatable {
            case wishlistAdded
            case wishlistRemoved
            case wishlistUpdateFailed
        }

        let id = UUID()
        let kind: Kind

        var message: String {
            switch kind {
            case .wishlistAdded: String(localized: "위시리스트에 추가되었어요.")
            case .wishlistRemoved: String(localized: "위시리스트에서 삭제되었어요.")
            case .wishlistUpdateFailed: String(localized: "위시리스트를 변경하지 못했어요.")
            }
        }
    }

    // MARK: - 화면 상태

    private(set) var loadState: LoadState = .idle
    private(set) var user: AppUser?
    /// 위시리스트에 담은 순서대로 정렬된 책
    private(set) var wishlistBooks: [Book] = []
    /// 최신순 리뷰
    private(set) var reviewItems: [ReviewItem] = []
    /// 위시리스트 변경 요청이 진행 중인 책 (중복 탭 방지)
    private(set) var updatingWishlistBookIDs: Set<Book.ID> = []
    private(set) var feedback: Feedback?

    var nickname: String { user?.nickname ?? "" }

    /// 마이페이지에 보여줄 최근 리뷰 (최대 4개)
    var previewReviewItems: [ReviewItem] {
        Array(reviewItems.prefix(Self.previewReviewLimit))
    }

    // MARK: - 의존성

    /// 이 화면이 보여 주는 계정 (설정·책 상세 등 하위 화면에도 같은 계정을 넘김)
    let userId: String
    private let bookService: any BookService
    private let userService: any UserService
    private let reviewService: any ReviewService

    init(userId: String, services: AppServices) {
        self.userId = userId
        self.bookService = services.book
        self.userService = services.user
        self.reviewService = services.review
    }

    // MARK: - 조회

    /// 화면에 들어올 때마다 호출 (다른 탭에서 위시리스트가 바뀌었을 수 있어서 매번 새로 불러옴)
    /// - 이미 한 번 불러왔다면 로딩 화면 없이 조용히 갱신
    func load() async {
        if loadState != .loaded {
            loadState = .loading
        }

        do {
            // ---- 유저(위시리스트 id)와 내 리뷰를 동시에 조회 ----
            
            // async let: 여러 비동기 작업을 병렬적으로 구조적 동시성(structured concurrency) 패턴의 스코프(scope) 안에서 수행 할 수 있음
            // 즉, 여러 개의 비동기 작업을 동시에 시작하고, 필요할때 각 작업의 결과가 준비될 때까지 기다리지 않고 나머지 코드를 계속 실행 가능
            // 요청이 동시에 출발해서, try await에서 둘 다 끝날 때까지 기다림
            async let fetchedUser = userService.fetchUser(id: userId)
            async let fetchedReviews = reviewService.fetchReviews(userId: userId)
            let (user, reviews) = try await (fetchedUser, fetchedReviews)

            
            // ---- 위시리스트 책 + 리뷰한 책을 한 번에 조회 (중복 id 제거) ----
            
            // 1. reviews.map(\.bookId): 리뷰 배열에서 bookId만 뽑음 (\.bookId == { $0.bookId }. key path)
            // 2. user.wishlistBookIds + ...: 두 배열을 이어 붙임
            // 3. Set(...): 중복 제거
            // 4. Array(...): fetchBooks(ids:)가 배열을 받으니까 다시 배열로 바꿈
            let bookIds = Array(Set(user.wishlistBookIds + reviews.map(\.bookId)))
            let books = try await bookService.fetchBooks(ids: bookIds)
            
            // books.map { ($0.id, $0) }: 각 책을 (id, 책) 튜플로 바꿈
            // Dictionary(uniqueKeysWithValues:): 그 튜플 배열로 [id: 책] 딕셔너리를 만듦
            // -> 배열에서 first(where:) 로 찾는게 아니라, 딕셔너리로 바로 찾을 수 있음
            // uniqueKeysWithValues: 같은 키가 두 번 들어오면 앱이 죽음. 근데 이미 Set()으로 중복 제거 완ㅋㅋ
            let bookByID = Dictionary(uniqueKeysWithValues: books.map { ($0.id, $0) })

            self.user = user
            wishlistBooks = user.wishlistBookIds.compactMap { bookByID[$0] } // compactMap: nil을 결과에서 제외
            reviewItems = reviews.map { ReviewItem(review: $0, book: bookByID[$0.bookId]) }
            loadState = .loaded
        } catch is CancellationError {
            // 불러오는 중에 화면을 벗어나 작업이 취소됨 → 실패가 아니므로 그대로 둠 (다시 들어오면 재시도)
            return
        } catch {
            // 이미 보여주던 데이터가 있으면 유지하고, 처음 불러오다 실패했을 때만 실패 화면
            if loadState != .loaded {
                loadState = .failed
            }
        }
    }

    // MARK: - 위시리스트

    func isWishlisted(_ book: Book) -> Bool {
        wishlistBooks.contains(book)
    }

    func isUpdatingWishlist(_ book: Book) -> Bool {
        updatingWishlistBookIDs.contains(book.id)
    }

    /// 하트 탭: 위시리스트에 있으면 빼고, 없으면 다시 담기
    /// - 마이페이지 / 위시리스트 카드에서는 항상 "빼기"
    /// - 책 상세에서 하트를 껐다가 다시 켜면 "담기"
    func toggleWishlist(_ book: Book) async {
        guard !updatingWishlistBookIDs.contains(book.id) else { return }

        updatingWishlistBookIDs.insert(book.id)
        defer { updatingWishlistBookIDs.remove(book.id) }

        if let index = wishlistBooks.firstIndex(of: book) {
            await remove(book, at: index)
        } else {
            await add(book)
        }
    }

    /// 화면에서 먼저 빼고(낙관적 업데이트), 실패하면 원래 자리로 되돌림
    private func remove(_ book: Book, at index: Int) async {
        wishlistBooks.remove(at: index)

        do {
            try await userService.removeFromWishlist(userId: userId, bookId: book.id)
            feedback = Feedback(kind: .wishlistRemoved)
        } catch {
            wishlistBooks.insert(book, at: min(index, wishlistBooks.count))
            feedback = Feedback(kind: .wishlistUpdateFailed)
        }
    }

    /// 맨 뒤에 먼저 추가하고(서버도 배열 끝에 추가됨), 실패하면 다시 뺌
    private func add(_ book: Book) async {
        wishlistBooks.append(book)

        do {
            try await userService.addToWishlist(userId: userId, bookId: book.id)
            feedback = Feedback(kind: .wishlistAdded)
        } catch {
            wishlistBooks.removeAll { $0.id == book.id }
            feedback = Feedback(kind: .wishlistUpdateFailed)
        }
    }

    /// 현재 토스트와 같은 요청일 때만 닫기 (새 토스트가 떴으면 유지)
    func dismissFeedback(id: Feedback.ID) {
        guard feedback?.id == id else { return }
        feedback = nil
    }
}
