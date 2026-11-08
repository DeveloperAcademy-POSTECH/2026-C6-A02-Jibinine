//
//  Book+Mock.swift
//  BookPizza
//
//  Created by kosoobin on 10/2/26.
//

import Foundation

/// Preview와 테스트에서 사용하는 대표 EPUB 도서 데이터
/// 실제 도서 목록은 Firestore를 단일 기준으로 사용한다.
nonisolated extension Book {
    static let mock = mocks[0]

    /// 실제 표지 Asset이 준비되기 전까지 placeholder를 사용한다.
    static let mockCoverAssetNames: [Book.ID: String] = [:]

    static let mocks: [Book] = [
        Book(
            id: "book-1",
            title: "만년 샤쓰",
            author: "방정환",
            publisher: nil,
            publishedYear: 1927,
            pageCount: nil,
            genre: "아동문학",
            language: .korean,
            summary: "가난 속에서도 명랑함을 잃지 않는 학생 창남이 자신의 옷을 다른 이와 어머니에게 내어준 사연을 통해 배려와 존엄의 의미를 전하는 이야기입니다.",
            isVisible: true,
            coverImageURL: nil,
            epubStoragePath: "books/book-1/content.epub",
            epubPageCount: nil,
            sourceName: "위키문헌",
            sourceURL: "https://ko.wikisource.org/wiki/%EB%A7%8C%EB%85%84_%EC%85%94%EC%B8%A0"
        ),
        Book(
            id: "book-2",
            title: "사호 일단",
            author: "채만식",
            publisher: nil,
            publishedYear: nil,
            pageCount: nil,
            genre: "풍자소설",
            language: .korean,
            summary: "부와 체면 속에서 평온해 보이는 박주사 집안의 내면을 따라가며 가족 관계에 감춰진 욕망과 균열을 풍자적으로 드러내는 작품입니다.",
            isVisible: true,
            coverImageURL: nil,
            epubStoragePath: "books/book-2/content.epub",
            epubPageCount: nil,
            sourceName: "위키문헌",
            sourceURL: "https://ko.wikisource.org/wiki/%EC%82%AC%ED%98%B8%EC%9D%BC%EB%8B%A8"
        ),
        Book(
            id: "book-3",
            title: "병상 이후",
            author: "이상",
            publisher: nil,
            publishedYear: nil,
            pageCount: nil,
            genre: "심리소설",
            language: .korean,
            summary: "병상에 누운 인물이 죽음의 공포와 무력감을 통과하며 다시 창작과 삶의 가능성을 붙잡으려는 내면을 실험적인 문체로 그린 작품입니다.",
            isVisible: true,
            coverImageURL: nil,
            epubStoragePath: "books/book-3/content.epub",
            epubPageCount: nil,
            sourceName: "위키문헌",
            sourceURL: "https://ko.wikisource.org/wiki/%EB%B3%91%EC%83%81_%EC%9D%B4%ED%9B%84"
        ),
        Book(
            id: "book-4",
            title: "도시와 유령",
            author: "이효석",
            publisher: nil,
            publishedYear: 1928,
            pageCount: nil,
            genre: "사회소설",
            language: .korean,
            summary: "도시의 화려함 뒤에서 잠자리조차 얻지 못한 노동자와 빈민의 삶을 마주한 화자가 누가 진짜 유령인지 되묻는 사회 고발적 단편입니다.",
            isVisible: true,
            coverImageURL: nil,
            epubStoragePath: "books/book-4/content.epub",
            epubPageCount: nil,
            sourceName: "위키문헌",
            sourceURL: "https://ko.wikisource.org/wiki/%EB%8F%84%EC%8B%9C%EC%99%80_%EC%9C%A0%EB%A0%B9"
        ),
        // 국문·영문 필터 확인용 영문 도서
        Book(
            id: "book-en-1",
            title: "The Gift of the Magi",
            author: "O. Henry",
            publisher: nil,
            publishedYear: 1905,
            pageCount: nil,
            genre: "단편소설",
            language: .english,
            summary: "가난한 젊은 부부 델라와 짐이 크리스마스 선물을 마련하려고 각자 가장 아끼는 것을 내어주며 서로를 향한 사랑을 확인하는 이야기입니다.",
            isVisible: true,
            coverImageURL: nil,
            epubStoragePath: "books/book-en-1/content.epub",
            epubPageCount: nil,
            sourceName: "Wikisource",
            sourceURL: "https://en.wikisource.org/wiki/The_Gift_of_the_Magi"
        )
    ]
}
