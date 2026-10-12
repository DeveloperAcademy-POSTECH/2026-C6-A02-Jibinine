//
//  ProfileSetupViewModel.swift
//  BookPizza
//
//  Created by kosoobin on 10/13/26.
//

import Foundation
import Observation

/// 프로필 설정 화면 상태와 로직 (닉네임 + 독서 스타일 → AppUser 생성)
@Observable
final class ProfileSetupViewModel {
    static let nicknameMaxLength = 5

    // MARK: - 입력

    var nickname = "" {
        didSet { // 값이 변경된 직후에 호출, 프로퍼티(속성)의 값이 새로 변경된 직후에 자동으로 호출되는 프로퍼티 옵저버(Property Observer) 임.
            // 최대 글자 수를 넘으면 잘라냄
            if nickname.count > Self.nicknameMaxLength {
                nickname = String(nickname.prefix(Self.nicknameMaxLength))
            }
        }
    }
    var selectedSpeed: ReadingSpeed?

    // MARK: - 상태

    private(set) var isLoading = false
    var errorMessage: String?

    /// "회원가입 완료" 버튼 활성화 조건
    var canComplete: Bool {
        !trimmedNickname.isEmpty && selectedSpeed != nil && !isLoading
    }

    private var trimmedNickname: String {
        nickname.trimmingCharacters(in: .whitespaces)
    }

    private let userId: String
    private let userService: any UserService

    /// - Parameter userId: 로그인한 계정의 uid (AppUser.id로 사용)
    init(userId: String, userService: any UserService) {
        self.userId = userId
        self.userService = userService
    }

    // MARK: - 액션

    /// AppUser를 Firestore에 저장. 성공하면 true (화면에서 session.refresh() 호출 → 메인 탭으로)
    func complete() async -> Bool {
        guard canComplete, let selectedSpeed else { return false }
        isLoading = true
        // true로 켜는 이유:
        // 1. 로딩 표시
        // : 사용자가 눌린 건지 모르니까, 버튼 자리에 로딩 표시를 보여줘야함
        // 2. 중복 저장
        // 사용자가 답답해서 버튼을 여러 번 누르면 저장이 여러 번 실행될 수 있음
        // 그래서 시작하자마자 true로 켜서 화면이 이 값을 보고 알아서 바뀜
        
        defer { isLoading = false }
        // defer: : 작성된 위치와 상관없이, 코드가 스코프를 빠져나갈 때 가장 마지막에 실행됨.
        // 저장이 끝나면 다시 false로 꺼야 함. 안 끄면 로딩이 영원히 돌고 버튼도 계속 막힘.
        // 켰으면 반드시 꺼야하기 때문에 코드에서 한 쌍으로 둔다.

        let user = AppUser(
            id: userId,
            nickname: trimmedNickname,
            readingSpeed: selectedSpeed,
            wishlistBookIds: [],
            isNotificationEnabled: true
        )
        do {
            try await userService.createUser(user)
            return true
        } catch {
            errorMessage = "프로필을 저장하지 못했어요. 잠시 후 다시 시도해 주세요."
            return false
        }
    }
}
