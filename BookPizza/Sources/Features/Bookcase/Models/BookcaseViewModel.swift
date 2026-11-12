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

    /// 입력값 변경과 즉시 검색
    /// - 책장 진입 때 불러온 전체 책에서 바로 걸러내므로 서버 요청·디바운스가 필요 없음
    func updateSearchText(_ text: String) {
        searchText = text

        guard hasSearchKeyword else {
            clearSearch()
            return
        }

        // 초기 조회 완료 전 입력은 보관했다가 조회가 끝나면 load()에서 반영
        guard loadState == .loaded else { return }

        applySearch()
    }

    /// 검색 취소와 전체 목록 복원
    func clearSearch() {
        searchText = ""
        searchState = .idle
        matchedBooks = allBooks
    }

    /// 검색 실패 이후의 재시도
    func retrySearch() {
        guard hasSearchKeyword, loadState == .loaded else { return }
        applySearch()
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
            applySearch()
        } catch {
            allBooks = []
            matchedBooks = []
            searchState = .idle
            loadState = .failed
        }
    }

    /// 공백과 줄바꿈을 제외한 유효 검색어 존재 여부
    private var hasSearchKeyword: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 이미 불러온 전체 책에서 제목·작가로 검색
    /// - 기존에는 검색마다 Firestore에서 전체 책을 다시 받아온 뒤 앱에서 걸러냈음
    private func applySearch() {
        let keyword = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        matchedBooks = keyword.isEmpty
            ? allBooks
            : allBooks.filter { $0.matches(keyword: keyword) }
        searchState = .idle
    }
}
