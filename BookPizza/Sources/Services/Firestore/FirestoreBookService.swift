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
        try await books.order(by: "title")
            .fetchModels(Book.self)
            .filter(\.isVisibleInCatalog)
    }

    func fetchBook(id: String) async throws -> Book {
        try await books.document(id).fetchModel(Book.self)
    }

    func fetchBooks(ids: [String]) async throws -> [Book] {
        // 기존 방·위시리스트가 참조하는 숨김 책도 ID 조회는 유지한다.
        try await books.fetchModels(Book.self, ids: ids)
    }

    func searchBooks(keyword: String, by field: BookSearchField) async throws -> [Book] {
        // Firestore는 부분 문자열 검색을 지원하지 않아서, 전체를 받아온 뒤 앱에서 필터링
        try await fetchBooks().filter { field.matches($0, keyword: keyword) }
    }

    func updateEPUBPageCount(bookId: String, storagePath: String, pageCount: Int) async throws {
        let reference = books.document(bookId)
        // 측정 중 책의 원본 경로가 바뀌면 이전 EPUB의 쪽수로 덮지 않는다.
        // 같은 값이면 쓰기를 생략하고, 변경이 필요할 때도 전체 책 문서를 다시 저장하지 않는다.
        _ = try await Firestore.firestore().runTransaction { transaction, errorPointer -> Any? in
            do {
                let snapshot = try transaction.getDocument(reference)
                guard snapshot.exists else { throw ServiceError.notFound }
                var book = try snapshot.data(as: Book.self)
                guard book.id == bookId else { throw ServiceError.notFound }
                let previousPageCount = book.epubPageCount
                try book.recordEPUBPageCount(pageCount, storagePath: storagePath)
                if previousPageCount != pageCount {
                    transaction.updateData(["epubPageCount": pageCount], forDocument: reference)
                }
                return true
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
    }
}
