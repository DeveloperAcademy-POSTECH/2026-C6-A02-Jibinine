//
//  MockUserService.swift
//  BookPizza
//
//  Created by kosoobin on 10/5/26.
//

import Foundation

/// 목업 데이터로 동작하는 UserService. 앱 실행 중에는 변경 사항이 메모리에 유지됨
actor MockUserService: UserService {
    private var users: [String: AppUser]

    init(users: [AppUser] = AppUser.mocks) {
        self.users = Dictionary(uniqueKeysWithValues: users.map { ($0.id, $0) })
    }

    func fetchUser(id: String) async throws -> AppUser {
        guard let user = users[id] else {
            throw ServiceError.notFound
        }
        return user
    }

    func fetchUsers(ids: [String]) async throws -> [AppUser] {
        ids.compactMap { users[$0] }
    }

    func createUser(_ user: AppUser, termsVersion: String) async throws {
        users[user.id] = user
    }

    func updateNickname(userId: String, nickname: String) async throws {
        try update(userId) { $0.nickname = nickname }
    }

    func updateNotificationEnabled(userId: String, isEnabled: Bool) async throws {
        try update(userId) { $0.isNotificationEnabled = isEnabled }
    }

    func addToWishlist(userId: String, bookId: String) async throws {
        try update(userId) { user in
            guard !user.wishlistBookIds.contains(bookId) else { return }
            user.wishlistBookIds.append(bookId)
        }
    }

    func removeFromWishlist(userId: String, bookId: String) async throws {
        try update(userId) { $0.wishlistBookIds.removeAll { $0 == bookId } }
    }

    func deleteUser(id: String) async throws {
        users[id] = nil
    }

    // MARK: - Private

    /// 사용자를 찾아서 수정 후 다시 저장
    private func update(_ userId: String, _ change: (inout AppUser) -> Void) throws {
        guard var user = users[userId] else {
            throw ServiceError.notFound
        }
        change(&user)
        users[userId] = user
    }
}
