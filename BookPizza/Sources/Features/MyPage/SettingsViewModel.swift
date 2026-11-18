//
//  SettingsViewModel.swift
//  BookPizza
//
//  Created by kosoobin on 10/16/26.
//

import Foundation
import Observation

/// 마이페이지 설정 화면 상태와 로직 (닉네임 수정 / 앱 알림 / 로그아웃 / 탈퇴)
@Observable
final class SettingsViewModel {
    /// 알럿에 보여줄 제목 + 내용
    struct AlertContent: Equatable {
        let title: String
        let message: String
    }

    // MARK: - 닉네임 / 알림

    /// 입력 중인 닉네임 (최대 글자 수는 프로필 설정과 같은 규칙, 자르기는 limitNicknameLength에서 처리)
    var nickname = ""
    /// 닉네임을 최대 글자 수보다 길게 입력하려고 했는지 (입력칸 테두리와 안내 문구 표시용)
    /// - 넘겨 입력하면 켜지고, 글자를 지워 최대 글자 수보다 짧아지면 꺼진다
    private(set) var isNicknameOverLimit = false
    private(set) var isNotificationEnabled = true
    /// 서버에 저장된 사용자 정보 (닉네임이 바뀌었는지 비교하는 기준)
    private(set) var user: AppUser?
    private(set) var isSavingNickname = false

    /// "수정하기" 버튼 활성화: 비어 있지 않고, 저장된 닉네임과 다를 때
    var canSaveNickname: Bool {
        !trimmedNickname.isEmpty
            && trimmedNickname.count <= ProfileSetupViewModel.nicknameMaxLength
            && trimmedNickname != user?.nickname
            && !isSavingNickname
    }

    /// 불러온 닉네임을 모두 지워 빈 칸이 됐는지 (불러오기 전에는 안내하지 않는다)
    var isNicknameEmpty: Bool {
        user != nil && trimmedNickname.isEmpty
    }

    /// 최대 글자 수를 넘긴 닉네임을 잘라내고, 안내 표시 여부를 갱신한다
    /// - 입력칸이 넘친 값을 먼저 받은 뒤 잘린 값으로 다시 그려지도록, View의 onChange에서 부른다
    func limitNicknameLength() {
        let maximumLength = ProfileSetupViewModel.nicknameMaxLength
        if nickname.count > maximumLength {
            isNicknameOverLimit = true
            nickname = String(nickname.prefix(maximumLength))
        } else if nickname.count < maximumLength {
            isNicknameOverLimit = false
        }
    }

    private var trimmedNickname: String {
        nickname.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - 알럿 상태

    var isConfirmingSignOut = false
    /// Apple 계정 탈퇴 확인 알럿
    var isConfirmingAppleDeletion = false
    /// 이메일 계정 탈퇴: 비밀번호 입력 알럿 (확인 겸 본인 확인)
    var isAskingPassword = false
    var password = ""
    /// 닉네임 / 알림 설정 등 설정 화면의 안내 알럿 (nil이면 닫힘)
    var alert: AlertContent?
    /// 탈퇴 실패 안내 (탈퇴 안내 화면에서 표시). 설정 화면 알럿과 겹치지 않게 따로 둠
    var deletionErrorMessage: String?

    private(set) var isProcessing = false
    /// 로그인 방식 (화면에 들어올 때 load()로 확인)
    private(set) var provider: AuthProvider?

    private let userId: String
    private let authService: any AuthService
    private let userService: any UserService
    private let roomService: any RoomService
    private let reviewService: any ReviewService
    /// Apple 재인증 창이 떠 있는 동안 살아 있어야 해서 프로퍼티로 보관
    private let appleSignIn = AppleSignInCoordinator()

    /// - user: 이미 알고 있는 사용자 정보가 있으면 넘겨서 화면을 바로 채움 (load()에서 최신으로 다시 받아옴)
    init(userId: String, services: AppServices, user: AppUser? = nil) {
        self.userId = userId
        self.authService = services.auth
        self.userService = services.user
        self.roomService = services.room
        self.reviewService = services.review
        if let user { apply(user) }
    }

    /// 화면에 들어올 때: 로그인 방식(탈퇴 시 재인증 방법) + 최신 사용자 정보
    func load() async {
        provider = await authService.currentUser?.provider
        do {
            apply(try await userService.fetchUser(id: userId))
        } catch {
            // 미리 받은 정보가 없을 때만 안내 (있으면 그걸로 계속 사용)
            if user == nil {
                alert = AlertContent(title: String(localized: "불러오기 실패"), message: String(localized: "사용자 정보를 불러오지 못했어요."))
            }
        }
    }

    // MARK: - 닉네임 수정

    /// "수정하기" 탭. 성공하면 바뀐 사용자 정보를 돌려줌 (화면에서 세션에 반영)
    func saveNickname() async -> AppUser? {
        guard canSaveNickname, var updatedUser = user else { return nil } // 저장해도 되는지 확인
        let newNickname = trimmedNickname
        isSavingNickname = true
        defer { isSavingNickname = false } // 함수가 끝나기 직전에 이걸 실행. 성공이든 실패든 끝날 때 반드시 스피너를 끈다

        do {
            try await userService.updateNickname(userId: userId, nickname: newNickname) // 서버에 저장
            updatedUser.nickname = newNickname
            apply(updatedUser)
            return updatedUser
        } catch {
            alert = AlertContent(title: String(localized: "닉네임 수정 실패"), message: String(localized: "잠시 후 다시 시도해 주세요."))
            return nil
        }
    }

    // MARK: - 앱 알림 설정

    /// 토글 변경: 화면에서 먼저 바꾸고(낙관적 업데이트), 저장 실패하면 되돌림
    func setNotificationEnabled(_ isEnabled: Bool) async {
        guard isNotificationEnabled != isEnabled else { return }
        isNotificationEnabled = isEnabled

        do {
            try await userService.updateNotificationEnabled(userId: userId, isEnabled: isEnabled)
            user?.isNotificationEnabled = isEnabled
        } catch {
            isNotificationEnabled = !isEnabled
            alert = AlertContent(title: String(localized: "알림 설정 실패"), message: String(localized: "잠시 후 다시 시도해 주세요."))
        }
    }

    /// 받아온 사용자 정보로 화면 상태 채우기
    private func apply(_ user: AppUser) {
        self.user = user
        nickname = user.nickname
        isNotificationEnabled = user.isNotificationEnabled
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
    /// 2. 참여 중인 방마다 나가기 (leaveRoom이 내 메모·첨부 파일·대화·댓글을 먼저 지우고 참여 정보를 삭제)
    /// 3. 내가 쓴 리뷰 모두 삭제
    ///    (2, 3: 애플 정책 - 다른 사람에게 공개된 콘텐츠도 탈퇴 시 함께 삭제)
    /// 4. users 문서 삭제
    /// 5. Auth 계정 삭제
    private func deleteAccount(reauthenticate: () async throws -> Void) async -> Bool {
        isProcessing = true
        defer { isProcessing = false }

        do {
            try await reauthenticate()

            let rooms = try await roomService.fetchRooms(userId: userId)
            for room in rooms {
                try await roomService.leaveRoom(roomId: room.id, userId: userId)
            }
            try await reviewService.deleteReviews(userId: userId)
            try await userService.deleteUser(id: userId)

            try await authService.deleteAccount()
            return true
        } catch AppleSignInCoordinator.SignInError.canceled {
            return false // Apple 창을 닫음: 탈퇴 취소
        } catch {
            deletionErrorMessage = error.localizedDescription
            return false
        }
    }
}
