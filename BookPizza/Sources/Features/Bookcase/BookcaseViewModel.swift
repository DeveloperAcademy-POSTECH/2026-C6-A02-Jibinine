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

    private(set) var loadState: LoadState = .idle
    private(set) var searchState: SearchState = .idle
    private(set) var books: [Book] = []

    var searchText = ""
    var searchField: BookSearchField = .title

    var isSearchResultEmpty: Bool {
        loadState == .loaded
            && !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && books.isEmpty
    }

    @ObservationIgnored private let bookService: any BookService
    @ObservationIgnored private var allBooks: [Book] = []
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var searchRevision = 0

    init(bookService: any BookService) {
        self.bookService = bookService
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

    private func load() async {
        searchTask?.cancel()
        loadState = .loading

        do {
            let fetchedBooks = try await bookService.fetchBooks()
            allBooks = fetchedBooks
            books = fetchedBooks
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
