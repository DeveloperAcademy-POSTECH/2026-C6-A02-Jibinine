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

    private(set) var loadState: LoadState = .idle
    private(set) var books: [Book] = []

    @ObservationIgnored private let bookService: any BookService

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

    private func load() async {
        loadState = .loading

        do {
            books = try await bookService.fetchBooks()
            loadState = .loaded
        } catch {
            books = []
            loadState = .failed
        }
    }
}
