//
//  UserService.swift
//  BookPizza
//
//  Created by kosoobin on 10/5/26.
//

import Foundation

/// 사용자 데이터 접근 (users 컬렉션)
nonisolated protocol UserService: Sendable {
    func fetchUser(id: String) async throws -> AppUser

    /// 방 참여자 닉네임 표시, 리뷰 작성자 표시용
    func fetchUsers(ids: [String]) async throws -> [AppUser]

    /// 회원가입 마지막 단계 (프로필 설정)
    func createUser(_ user: AppUser) async throws

    /// 마이페이지 설정 > 닉네임 수정
    func updateNickname(userId: String, nickname: String) async throws

    /// 마이페이지 설정 > 앱 알림 설정
    func updateNotificationEnabled(userId: String, isEnabled: Bool) async throws

    /// 책 상세/마이페이지의 하트
    func addToWishlist(userId: String, bookId: String) async throws
    func removeFromWishlist(userId: String, bookId: String) async throws

    /// 탈퇴하기
    func deleteUser(id: String) async throws
}
