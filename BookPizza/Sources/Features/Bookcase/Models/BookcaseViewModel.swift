//
//  BookcaseViewModel.swift
//  BookPizza
//


import Foundation
import Observation

@MainActor
@Observable
final class BookcaseViewModel {
    /// 책장 전체 조회 상태
    enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case failed
    }

    /// 검색 요청 처리 상태
    enum SearchState: Equatable {
        case idle
        case searching
        case failed
    }

    /// 화면에 한 번 표시하는 사용자 피드백
    struct Feedback: Identifiable, Equatable {
        enum Kind: Equatable {
            case wishlistAdded
            case wishlistRemoved
            case wishlistUpdateFailed
        }

        let id = UUID()
        let kind: Kind
    }

    // MARK: - 화면 상태

    private(set) var loadState: LoadState = .idle
    private(set) var searchState: SearchState = .idle
    private(set) var wishlistBookIDs: Set<Book.ID> = []
    private(set) var updatingWishlistBookIDs: Set<Book.ID> = []
    private(set) var feedback: Feedback?

    // MARK: - 검색 입력

    var searchText = ""
    /// 국문·영문 필터. 검색어와 별개로 책 목록에 적용
    var languageFilter: BookLanguageFilter = .all

    /// 검색어와 언어 필터를 모두 반영한 책 목록
    var books: [Book] {
        matchedBooks.filter(languageFilter.includes)
    }

    /// 검색어 없이 언어 필터만으로 결과가 없는 상태
    var isFilterResultEmpty: Bool {
        loadState == .loaded
            && searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !allBooks.isEmpty
            && books.isEmpty
    }

    /// 검색 결과 없음 화면의 표시 조건
    var isSearchResultEmpty: Bool {
        loadState == .loaded
            && !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && books.isEmpty
    }

    // MARK: - 의존성 및 내부 상태

    private let userID: AppUser.ID?
    private let bookService: any BookService
    private let userService: (any UserService)?
    @ObservationIgnored private var allBooks: [Book] = []
    /// 검색어만 반영한 책 목록 (언어 필터 적용 전)
    private var matchedBooks: [Book] = []
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var searchRevision = 0

    init(
        userID: AppUser.ID,
        bookService: any BookService,
        userService: any UserService
    ) {
        self.userID = userID
        self.bookService = bookService
        self.userService = userService
    }

    /// Guest 책장은 사용자 데이터를 조회하지 않고 공개 책 목록만 구성합니다.
    init(bookService: any BookService) {
        userID = nil
        self.bookService = bookService
        userService = nil
    }

    // MARK: - 초기 조회

    /// 화면 최초 진입 시 중복 조회를 차단하는 초기 로드
    func loadIfNeeded() async {
        guard loadState == .idle else { return }
        await load()
    }

    /// 초기 로드 실패 이후의 재시도
    func retryLoading() async {
        await load()
    }

    /// 다른 탭에서 변경된 위시리스트만 책 목록 재로딩 없이 동기화
    func refreshWishlist() async {
        guard let userID, let userService else {
            await loadIfNeeded()
            return
        }

        guard loadState == .loaded else {
            await loadIfNeeded()
            return
        }

        do {
            let fetchedUser = try await userService.fetchUser(id: userID)
            wishlistBookIDs = Set(fetchedUser.wishlistBookIds)
        } catch is CancellationError {
            return
        } catch {
            // 이미 보여 주는 책장은 유지하고 다음 탭 진입에서 다시 동기화
            return
        }
    }

    // MARK: - 검색

    /// 입력값 변경과 검색 예약
    func updateSearchText(_ text: String) {
        searchText = text

        guard hasSearchKeyword else {
            clearSearch()
            return
        }

        // 초기 조회 완료 전 입력 보관 및 조회 완료 후 검색 실행
        guard loadState == .loaded else {
            cancelScheduledSearch()
            return
        }

        scheduleSearch()
    }

    /// 검색 취소와 전체 목록 복원
    func clearSearch() {
        cancelScheduledSearch()
        searchText = ""
        searchState = .idle
        matchedBooks = allBooks
    }

    /// 검색 실패 이후의 즉시 재시도
    func retrySearch() {
        guard hasSearchKeyword, loadState == .loaded else { return }
        scheduleSearch(delay: .zero)
    }

    // MARK: - 위시리스트

    /// 책의 위시리스트 포함 여부
    func isWishlisted(_ book: Book) -> Bool {
        wishlistBookIDs.contains(book.id)
    }

    /// 책별 위시리스트 요청 진행 여부
    func isUpdatingWishlist(_ book: Book) -> Bool {
        updatingWishlistBookIDs.contains(book.id)
    }

    /// 낙관적 갱신과 실패 시 롤백을 포함하는 위시리스트 변경
    func toggleWishlist(for book: Book) async {
        guard let userID, let userService else { return }
        guard !updatingWishlistBookIDs.contains(book.id) else { return }

        let wasWishlisted = wishlistBookIDs.contains(book.id)
        updatingWishlistBookIDs.insert(book.id)

        if wasWishlisted {
            wishlistBookIDs.remove(book.id)
        } else {
            wishlistBookIDs.insert(book.id)
        }

        defer { updatingWishlistBookIDs.remove(book.id) }

        do {
            if wasWishlisted {
                try await userService.removeFromWishlist(userId: userID, bookId: book.id)
                feedback = Feedback(kind: .wishlistRemoved)
            } else {
                try await userService.addToWishlist(userId: userID, bookId: book.id)
                feedback = Feedback(kind: .wishlistAdded)
            }
        } catch {
            if wasWishlisted {
                wishlistBookIDs.insert(book.id)
            } else {
                wishlistBookIDs.remove(book.id)
            }
            feedback = Feedback(kind: .wishlistUpdateFailed)
        }
    }

    /// 현재 피드백과 일치하는 표시 요청의 해제
    func dismissFeedback(id: Feedback.ID) {
        guard feedback?.id == id else { return }
        feedback = nil
    }

    // MARK: - 내부 데이터 처리

    /// 인증 사용자는 책·사용자 정보를 동시에 조회하고 Guest는 공개 책 목록만 조회합니다.
    private func load() async {
        cancelScheduledSearch()
        searchState = .idle
        loadState = .loading

        do {
            if let userID, let userService {
                async let booksRequest = bookService.fetchBooks()
                async let userRequest = userService.fetchUser(id: userID)
                let (fetchedBooks, fetchedUser) = try await (booksRequest, userRequest)

                allBooks = fetchedBooks
                matchedBooks = fetchedBooks
                wishlistBookIDs = Set(fetchedUser.wishlistBookIds)
            } else {
                let fetchedBooks = try await bookService.fetchBooks()
                allBooks = fetchedBooks
                matchedBooks = fetchedBooks
                wishlistBookIDs = []
            }
            loadState = .loaded

            // 로딩 중 입력된 현재 검색 조건의 즉시 반영
            guard hasSearchKeyword else { return }
            searchRevision += 1
            let revision = searchRevision
            await search(revision: revision)
        } catch {
            allBooks = []
            matchedBooks = []
            searchState = .idle
            loadState = .failed
        }
    }

    /// 연속 입력 요청을 줄이기 위한 디바운스 검색 예약
    private func scheduleSearch(delay: Duration = .milliseconds(300)) {
        searchTask?.cancel()
        searchRevision += 1
        let revision = searchRevision

        searchTask = Task { [weak self] in
            do {
                try await Task.sleep(for: delay)
                guard !Task.isCancelled else { return }
                await self?.search(revision: revision)
            } catch {
                return
            }
        }
    }

    /// 예약된 검색 취소와 이전 검색 결과 무효화
    private func cancelScheduledSearch() {
        searchTask?.cancel()
        searchTask = nil
        searchRevision += 1
    }

    /// 공백과 줄바꿈을 제외한 유효 검색어 존재 여부
    private var hasSearchKeyword: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 최신 요청 여부를 검증하는 검색 결과 반영
    private func search(revision: Int) async {
        let keyword = searchText.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !keyword.isEmpty else {
            matchedBooks = allBooks
            searchState = .idle
            return
        }

        searchState = .searching

        do {
            let results = try await bookService.searchBooks(keyword: keyword)
            guard revision == searchRevision else { return }
            matchedBooks = results
            searchState = .idle
        } catch is CancellationError {
            return
        } catch {
            guard revision == searchRevision else { return }
            searchState = .failed
        }
    }
}
