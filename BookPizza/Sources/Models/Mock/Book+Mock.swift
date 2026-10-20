//
//  Book+Mock.swift
//  BookPizza
//
//  Created by kosoobin on 10/2/26.
//

import Foundation

// 프리뷰용 목업 데이터 (서지정보는 실제와 다를 수 있음)
nonisolated extension Book {
    static let mock = mocks[0]

    /// Mock 책 ID와 Asset Catalog 표지 이름의 연결
    static let mockCoverAssetNames: [Book.ID: String] = [
        "book-1": "book-1",
        "book-2": "book-2",
        "book-3": "book-3",
        "book-4": "book-4"
    ]

    static let mocks: [Book] = [
        Book(
            id: "book-1",
            title: "칵테일, 러브, 좀비",
            author: "조예은",
            publisher: "안전가옥",
            publishedYear: 2023,
            pageCount: 240,
            genre: "소설",
            summary: "책 소개 목업 텍스트입니다.",
            coverImageURL: nil,
            pdfURL: nil,
            epubStoragePath: nil,
            epubPageCount: nil,
            sourceName: nil,
            sourceURL: nil
        ),
        Book(
            id: "book-2",
            title: "모순",
            author: "양귀자",
            publisher: "쓰다",
            publishedYear: 2013,
            pageCount: 320,
            genre: "소설",
            summary: "책 소개 목업 텍스트입니다.",
            coverImageURL: nil,
            pdfURL: nil,
            epubStoragePath: nil,
            epubPageCount: nil,
            sourceName: nil,
            sourceURL: nil
        ),
        Book(
            id: "book-3",
            title: "싯다르타",
            author: "헤르만 헤세",
            publisher: "민음사",
            publishedYear: 2002,
            pageCount: 200,
            genre: "고전",
            summary: "책 소개 목업 텍스트입니다.",
            coverImageURL: nil,
            pdfURL: nil,
            epubStoragePath: nil,
            epubPageCount: nil,
            sourceName: nil,
            sourceURL: nil
        ),
        Book(
            id: "book-4",
            title: "달러구트 꿈 백화점",
            author: "이미예",
            publisher: "팩토리나인",
            publishedYear: 2020,
            pageCount: 300,
            genre: "판타지",
            summary: "책 소개 목업 텍스트입니다.",
            coverImageURL: nil,
            pdfURL: nil,
            epubStoragePath: nil,
            epubPageCount: nil,
            sourceName: nil,
            sourceURL: nil
        )
    ]
}
