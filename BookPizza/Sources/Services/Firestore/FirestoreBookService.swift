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
        // 앱 시작 때 미리 불러온 목록과 진행 중인 요청을 책장·홈·방 만들기가 함께 쓴다
        try await BookCatalogCache.shared.books {
            // 책장 정렬: 가나다순
            try await books.order(by: "title")
                .fetchModels(Book.self)
                .filter(\.isVisibleInCatalog)
        }
    }

    func fetchBook(id: String) async throws -> Book {
        try await books.document(id).fetchModel(Book.self)
    }

    func fetchBooks(ids: [String]) async throws -> [Book] {
        // 기존 방·위시리스트가 참조하는 숨김 책도 ID 조회는 유지한다.
        try await books.fetchModels(Book.self, ids: ids)
    }

    func searchBooks(keyword: String) async throws -> [Book] {
        // Firestore는 부분 문자열 검색을 지원하지 않아서, 전체를 받아온 뒤 앱에서 필터링
        try await fetchBooks().filter { $0.matches(keyword: keyword) }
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
        // 서버에서 확인된 쪽수만 반영한다. 같은 책을 닫을 때마다 전체 목록을 다시 받지 않는다.
        await BookCatalogCache.shared.recordPageCount(bookId: bookId, storagePath: storagePath, pageCount: pageCount)
    }
}

/// 전체 책 목록을 잠시 보관하고, 같은 시점의 요청을 하나로 합친다.
/// - 앱 시작 때 미리 불러와 두면 책장 탭을 처음 열 때 기다리지 않음
/// - 쪽수 저장 결과는 해당 책에만 반영하고, 나머지 목록과 보관 시각은 유지한다
actor BookCatalogCache {
    static let shared = BookCatalogCache()

    /// 보관한 목록을 그대로 쓰는 시간
    private static let lifetime: Duration = .seconds(5 * 60)

    private struct PageCountUpdate {
        let revision: UInt64
        let storagePath: String
        let pageCount: Int
    }

    private var cached: (books: [Book], fetchedAt: ContinuousClock.Instant)?
    private var request: (task: Task<[Book], Error>, revision: UInt64)?
    private var pageCountRevision: UInt64 = 0
    // 조회를 기다리는 모든 호출자도, 조회 도중 저장된 최신 쪽수를 적용받는다.
    private var pageCountUpdates: [String: PageCountUpdate] = [:]

    func books(fetch: @escaping @Sendable () async throws -> [Book]) async throws -> [Book] {
        if let cached, ContinuousClock.now - cached.fetchedAt < Self.lifetime {
            return cached.books
        }
        if let request {
            let books = try await request.task.value
            return applyingPageCounts(to: books, after: request.revision)
        }

        let revision = pageCountRevision
        let request = Task { try await fetch() }
        self.request = (request, revision)
        defer { self.request = nil }

        // 실패한 결과는 보관하지 않아 다시 시도하면 새로 조회한다
        let books = applyingPageCounts(to: try await request.value, after: revision)
        cached = (books, .now)
        return books
    }

    func recordPageCount(bookId: String, storagePath: String, pageCount: Int) {
        pageCountRevision &+= 1
        pageCountUpdates[bookId] = PageCountUpdate(revision: pageCountRevision,
                                                  storagePath: storagePath, pageCount: pageCount)
        if let index = cached?.books.firstIndex(where: { $0.id == bookId && $0.epubStoragePath == storagePath }) {
            cached?.books[index].epubPageCount = pageCount
        }
    }

    private func applyingPageCounts(to books: [Book], after revision: UInt64) -> [Book] {
        books.map { book in
            guard let update = pageCountUpdates[book.id], update.revision > revision,
                  book.epubStoragePath == update.storagePath else { return book }
            var book = book
            book.epubPageCount = update.pageCount
            return book
        }
    }
}
