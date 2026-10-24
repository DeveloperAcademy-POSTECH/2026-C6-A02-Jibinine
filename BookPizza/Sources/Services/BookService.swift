//
//  BookService.swift
//  BookPizza
//
//  Created by kosoobin on 10/5/26.
//

import Foundation

/// 책 검색 기준 (책장, 방 만들기의 책 검색)
nonisolated enum BookSearchField: CaseIterable, Hashable, Sendable {
    case title
    case author
}

/// 책 데이터 접근 (books 컬렉션)
nonisolated protocol BookService: Sendable {
    /// 책장: 앱에 등록된 전체 책
    func fetchBooks() async throws -> [Book]

    /// 책 상세
    func fetchBook(id: String) async throws -> Book

    /// 위시리스트, 방 카드 등 여러 권을 id로 조회
    func fetchBooks(ids: [String]) async throws -> [Book]

    /// 제목 또는 작가 기준 검색
    func searchBooks(keyword: String, by field: BookSearchField) async throws -> [Book]

    /// 리더가 측정한 EPUB 전체 쪽수를 저장한다. 읽었던 원본 경로가 바뀌었으면 실패한다.
    func updateEPUBPageCount(bookId: String, storagePath: String, pageCount: Int) async throws
}

nonisolated extension BookSearchField {
    /// 검색어가 해당 기준(제목/작가)에 포함되는지. 빈 검색어는 전체 일치로 처리
    func matches(_ book: Book, keyword: String) -> Bool {
        let keyword = keyword.trimmingCharacters(in: .whitespaces)
        guard !keyword.isEmpty else { return true }
        switch self {
        case .title: return book.title.localizedCaseInsensitiveContains(keyword)
        case .author: return book.author.localizedCaseInsensitiveContains(keyword)
        }
    }
}
