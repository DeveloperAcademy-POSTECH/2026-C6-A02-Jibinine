//
//  SettingsViewModel.swift
//  BookPizza
//
//  Created by kosoobin on 10/16/26.
//

import Foundation
import Observation

/// 마이페이지 설정 화면 상태와 로직 (로그아웃 / 탈퇴)
@Observable
final class SettingsViewModel {
    // MARK: - 알럿 상태

    var isConfirmingSignOut = false
    /// Apple 계정 탈퇴 확인 알럿
    var isConfirmingAppleDeletion = false
    /// 이메일 계정 탈퇴: 비밀번호 입력 알럿 (확인 겸 본인 확인)
    var isAskingPassword = false
    var password = ""
    var errorMessage: String?

    private(set) var isProcessing = false
    /// 로그인 방식 (화면에 들어올 때 load()로 확인)
    private(set) var provider: AuthProvider?

    private let userId: String
    private let authService: any AuthService
    private let userService: any UserService
    private let roomService: any RoomService
    /// Apple 재인증 창이 떠 있는 동안 살아 있어야 해서 프로퍼티로 보관
    private let appleSignIn = AppleSignInCoordinator()

    init(userId: String, services: AppServices) {
        self.userId = userId
        self.authService = services.auth
        self.userService = services.user
        self.roomService = services.room
    }

    func load() async {
        provider = await authService.currentUser?.provider
    }

    /// "탈퇴하기" 탭: 로그인 방식에 맞는 확인 알럿 띄우기
    func requestDeletion() {
        switch provider {
        case .apple: isConfirmingAppleDeletion = true
        case .email, nil: isAskingPassword = true
        }
    }

    // MARK: - 탈퇴

    /// 이메일 계정 탈퇴 (비밀번호로 본인 확인)
    func deleteWithPassword() async -> Bool {
        let password = self.password
        self.password = ""
        return await deleteAccount {
            try await self.authService.reauthenticate(password: password)
        }
    }

    /// Apple 계정 탈퇴 (Apple 로그인으로 본인 확인 + Apple 토큰 철회)
    func deleteWithApple() async -> Bool {
        await deleteAccount {
            let credential = try await self.appleSignIn.signIn()
            try await self.authService.reauthenticateWithApple(idToken: credential.idToken, nonce: credential.nonce)
            if let code = credential.authorizationCode {
                try await self.authService.revokeAppleToken(authorizationCode: code)
            }
        }
    }

    /// 탈퇴 공통 순서. 성공하면 true (화면에서 session.refresh() 호출 → 로그인 화면)
    /// 1. 본인 확인 (실패하면 아무것도 지우지 않고 중단)
    /// 2. 참여 중인 방에서 모두 나가기
    /// 3. users 문서 삭제
    /// 4. Auth 계정 삭제
    private func deleteAccount(reauthenticate: () async throws -> Void) async -> Bool {
        isProcessing = true
        defer { isProcessing = false }

        do {
            try await reauthenticate()

            let rooms = try await roomService.fetchRooms(userId: userId)
            for room in rooms {
                try await roomService.leaveRoom(roomId: room.id, userId: userId)
            }
            try await userService.deleteUser(id: userId)

            try await authService.deleteAccount()
            return true
        } catch AppleSignInCoordinator.SignInError.canceled {
            return false // Apple 창을 닫음: 탈퇴 취소
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
