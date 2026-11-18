//
//  BookLanguageFilter.swift
//  BookPizza
//
//  Created by Eunbin Kim on 11/9/26.
//

import Foundation

/// 책장·방 만들기 책 검색에서 쓰는 언어 필터. 검색어와 별개로 책 목록에 적용한다.
nonisolated enum BookLanguageFilter: String, CaseIterable, Identifiable {
    case all
    case korean
    case english

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: String(localized: "전체")
        case .korean: BookLanguage.korean.title
        case .english: BookLanguage.english.title
        }
    }

    /// 필터 결과가 없을 때 보여 줄 안내 문구
    var emptyTitle: String {
        switch self {
        case .all: String(localized: "등록된 책이 없어요.")
        case .korean: String(localized: "국문 책이 없어요.")
        case .english: String(localized: "영문 책이 없어요.")
        }
    }

    func includes(_ book: Book) -> Bool {
        switch self {
        case .all: true
        case .korean: book.resolvedLanguage == .korean
        case .english: book.resolvedLanguage == .english
        }
    }
}
