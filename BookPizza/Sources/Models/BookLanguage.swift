//
//  BookLanguage.swift
//  BookPizza
//
//  Created by Eunbin Kim on 11/8/26.
//

import Foundation

/// 책 본문의 언어 (Firestore `books.language`에 "ko" / "en"으로 저장)
nonisolated enum BookLanguage: String, Codable, CaseIterable, Hashable, Sendable {
    case korean = "ko"
    case english = "en"

    var title: String {
        switch self {
        case .korean: String(localized: "국문")
        case .english: String(localized: "영문")
        }
    }
}
