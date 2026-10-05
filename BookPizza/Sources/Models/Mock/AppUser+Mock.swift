//
//  AppUser+Mock.swift
//  BookPizza
//
//  Created by kosoobin on 10/2/26.
//

import Foundation

// 프리뷰용 목업 데이터
nonisolated extension AppUser {
    /// 현재 로그인한 사용자 (마이페이지 등에서 사용)
    static let mock = mocks[0]

    static let mocks: [AppUser] = [
        AppUser(id: "user-1", nickname: "이브이", readingSpeed: .normal, wishlistBookIds: ["book-1", "book-3", "book-4"], isNotificationEnabled: true),
        AppUser(id: "user-2", nickname: "주키니", readingSpeed: .fast, wishlistBookIds: [], isNotificationEnabled: true),
        AppUser(id: "user-3", nickname: "헤잊르", readingSpeed: .slow, wishlistBookIds: ["book-2"], isNotificationEnabled: false),
        AppUser(id: "user-4", nickname: "고니야", readingSpeed: .normal, wishlistBookIds: [], isNotificationEnabled: true),
        AppUser(id: "user-5", nickname: "야이잭끼", readingSpeed: .fast, wishlistBookIds: [], isNotificationEnabled: true),
        AppUser(id: "user-6", nickname: "빈빈", readingSpeed: .slow, wishlistBookIds: ["book-4"], isNotificationEnabled: false)
    ]
}
