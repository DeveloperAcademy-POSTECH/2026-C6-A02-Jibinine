//
//  BookcaseViewModel.swift
//  BookPizza
//


import Foundation
import Observation

@MainActor
@Observable
final class BookcaseViewModel {
    enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case failed
    }

    enum SearchState: Equatable {
        case idle
        case searching
        case failed
    }

    struct Feedback: Identifiable, Equatable {
        enum Kind: Equatable {
            case wishlistAdded
            case wishlistUpdateFailed
        }

        let id = UUID()
        let kind: Kind
    }

    private(set) var loadState: LoadState = .idle
    private(set) var searchState: SearchState = .idle
    private(set) var books: [Book] = []
    private(set) var wishlistBookIDs: Set<Book.ID> = []
    private(set) var updatingWishlistBookIDs: Set<Book.ID> = []
    private(set) var feedback: Feedback?

    var searchText = ""
    var searchField: BookSearchField = .title

    var isSearchResultEmpty: Bool {
        loadState == .loaded
            && !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && books.isEmpty
    }

    @ObservationIgnored private let userID: AppUser.ID
    @ObservationIgnored private let bookService: any BookService
    @ObservationIgnored private let userService: any UserService
    @ObservationIgnored private var allBooks: [Book] = []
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

    func loadIfNeeded() async {
        guard loadState == .idle else { return }
        await load()
    }

    func retryLoading() async {
        await load()
    }

    func updateSearchText(_ text: String) {
        searchText = text
        scheduleSearch()
    }

    func selectSearchField(_ field: BookSearchField) {
        guard searchField != field else { return }
        searchField = field
        scheduleSearch(delay: .zero)
    }

    func clearSearch() {
        searchTask?.cancel()
        searchRevision += 1
        searchText = ""
        searchState = .idle
        books = allBooks
    }

    func retrySearch() {
        scheduleSearch(delay: .zero)
    }

    func isWishlisted(_ book: Book) -> Bool {
        wishlistBookIDs.contains(book.id)
    }

    func isUpdatingWishlist(_ book: Book) -> Bool {
        updatingWishlistBookIDs.contains(book.id)
    }

    func toggleWishlist(for book: Book) async {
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

    func dismissFeedback(id: Feedback.ID) {
        guard feedback?.id == id else { return }
        feedback = nil
    }

    private func load() async {
        searchTask?.cancel()
        loadState = .loading

        do {
            async let books = bookService.fetchBooks()
            async let user = userService.fetchUser(id: userID)
            let (fetchedBooks, fetchedUser) = try await (books, user)

            allBooks = fetchedBooks
            self.books = fetchedBooks
            wishlistBookIDs = Set(fetchedUser.wishlistBookIds)
            loadState = .loaded
        } catch {
            books = []
            loadState = .failed
        }
    }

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

    private func search(revision: Int) async {
        let keyword = searchText.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !keyword.isEmpty else {
            books = allBooks
            searchState = .idle
            return
        }

        searchState = .searching

        do {
            let results = try await bookService.searchBooks(keyword: keyword, by: searchField)
            guard revision == searchRevision else { return }
            books = results
            searchState = .idle
        } catch is CancellationError {
            return
        } catch {
            guard revision == searchRevision else { return }
            searchState = .failed
        }
    }
}
