//
//  BookService.swift
//  BookPizza
//
//  Created by kosoobin on 10/5/26.
//

import Foundation

/// 책 검색 기준 (책장, 방 만들기의 책 검색)
nonisolated enum BookSearchField {
    case title
    case author
}

/// 책 데이터 접근 (books 컬렉션)
nonisolated protocol BookService {
    /// 책장: 앱에 등록된 전체 책
    func fetchBooks() async throws -> [Book]

    /// 책 상세
    func fetchBook(id: String) async throws -> Book

    /// 위시리스트, 방 카드 등 여러 권을 id로 조회
    func fetchBooks(ids: [String]) async throws -> [Book]

    /// 제목 또는 작가 기준 검색
    func searchBooks(keyword: String, by field: BookSearchField) async throws -> [Book]
}
