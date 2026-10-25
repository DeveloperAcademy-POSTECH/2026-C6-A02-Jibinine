//
//  MockBookService.swift
//  BookPizza
//
//  Created by kosoobin on 10/5/26.
//

import Foundation

/// 목업 데이터로 동작하는 BookService (프리뷰, Firebase 연동 전 화면 작업용)
actor MockBookService: BookService {
    private var books: [Book]

    init(books: [Book] = Book.mocks) {
        self.books = books
    }

    func fetchBooks() async throws -> [Book] {
        visibleBooks
    }

    func fetchBook(id: String) async throws -> Book {
        guard let book = books.first(where: { $0.id == id }) else {
            throw ServiceError.notFound
        }
        return book
    }

    func fetchBooks(ids: [String]) async throws -> [Book] {
        // 기존 참조를 재현하도록 ID 조회에서는 노출 상태를 필터하지 않는다.
        books.filter { ids.contains($0.id) }
    }

    func searchBooks(keyword: String, by field: BookSearchField) async throws -> [Book] {
        visibleBooks.filter { field.matches($0, keyword: keyword) }
    }

    func updateEPUBPageCount(bookId: String, storagePath: String, pageCount: Int) async throws {
        guard let index = books.firstIndex(where: { $0.id == bookId }) else {
            throw ServiceError.notFound
        }
        try books[index].recordEPUBPageCount(pageCount, storagePath: storagePath)
    }

    private var visibleBooks: [Book] {
        books.filter(\.isVisibleInCatalog)
    }
}
