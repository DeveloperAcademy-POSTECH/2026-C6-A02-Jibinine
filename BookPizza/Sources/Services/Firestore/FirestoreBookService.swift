//
//  FirestoreBookService.swift
//  BookPizza
//
//  Created by kosoobin on 10/5/26.
//

import Foundation
import FirebaseFirestore

/// Firestore로 동작하는 BookService
nonisolated struct FirestoreBookService: BookService {
    private var books: CollectionReference {
        Firestore.firestore().collection(FirestoreCollection.books)
    }

    func fetchBooks() async throws -> [Book] {
        // 책장 정렬: 가나다순
        try await books.order(by: "title").fetchModels(Book.self)
    }

    func fetchBook(id: String) async throws -> Book {
        try await books.document(id).fetchModel(Book.self)
    }

    func fetchBooks(ids: [String]) async throws -> [Book] {
        try await books.fetchModels(Book.self, ids: ids)
    }

    func searchBooks(keyword: String, by field: BookSearchField) async throws -> [Book] {
        // Firestore는 부분 문자열 검색을 지원하지 않아서, 전체를 받아온 뒤 앱에서 필터링
        try await fetchBooks().filter { field.matches($0, keyword: keyword) }
    }
}
