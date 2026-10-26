//
//  GuestHomeViewModel.swift
//  BookPizza
//

import Foundation
import Observation

@MainActor
@Observable
final class GuestHomeViewModel {
    enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case failed
    }

    private(set) var books: [Book] = []
    private(set) var loadState: LoadState = .idle

    private let bookService: any BookService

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
            try Task.checkCancellation()
            loadState = .loaded
        } catch is CancellationError {
            return
        } catch {
            books = []
            loadState = .failed
        }
    }
}
