//
//  FirestoreUserService.swift
//  BookPizza
//
//  Created by kosoobin on 10/5/26.
//

import Foundation
import FirebaseFirestore

/// Firestore로 동작하는 UserService
nonisolated struct FirestoreUserService: UserService {
    private var users: CollectionReference {
        Firestore.firestore().collection(FirestoreCollection.users)
    }

    func fetchUser(id: String) async throws -> AppUser {
        try await users.document(id).fetchModel(AppUser.self)
    }

    func fetchUsers(ids: [String]) async throws -> [AppUser] {
        try await users.fetchModels(AppUser.self, ids: ids)
    }

    func createUser(_ user: AppUser, termsVersion: String) async throws {
        // 동의 기록은 앱에서 쓰지 않아 AppUser에 넣지 않고, 저장할 때만 덧붙인다
        var data = try Firestore.Encoder().encode(user)
        data["termsVersion"] = termsVersion
        data["termsAgreedAt"] = FieldValue.serverTimestamp()
        try await users.document(user.id).setData(data)
    }

    func updateNickname(userId: String, nickname: String) async throws {
        try await users.document(userId).updateData(["nickname": nickname])
    }

    func updateNotificationEnabled(userId: String, isEnabled: Bool) async throws {
        try await users.document(userId).updateData(["isNotificationEnabled": isEnabled])
    }

    func addToWishlist(userId: String, bookId: String) async throws {
        // arrayUnion: 배열에 없을 때만 추가 (중복 방지)
        try await users.document(userId).updateData([
            "wishlistBookIds": FieldValue.arrayUnion([bookId])
        ])
    }

    func removeFromWishlist(userId: String, bookId: String) async throws {
        try await users.document(userId).updateData([
            "wishlistBookIds": FieldValue.arrayRemove([bookId])
        ])
    }

    func deleteUser(id: String) async throws {
        // 탈퇴 전체 흐름(본인 확인 → 방 나가기 → users 삭제 → Auth 계정 삭제)은 SettingsViewModel에서 처리
        try await users.document(id).delete()
    }
}
