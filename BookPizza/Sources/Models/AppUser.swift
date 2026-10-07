//
//  AppUser.swift
//  BookPizza
//
//  Created by kosoobin on 10/2/26.
//

import Foundation

/// 앱 사용자 (FirebaseAuth.User와 이름 충돌을 피하려고 AppUser로 명명)
nonisolated struct AppUser: Identifiable, Codable, Hashable {
    /// Firebase Auth uid
    let id: String
    var nickname: String
    var readingSpeed: ReadingSpeed
    /// 위시리스트에 담은 책 id 목록 (책장/책 상세의 하트)
    var wishlistBookIds: [String]
    /// 마이페이지 설정 > 앱 알림 설정
    var isNotificationEnabled: Bool

    // 내가 쓴 리뷰는 저장하지 않음 → Review에서 userId로 조회
}
