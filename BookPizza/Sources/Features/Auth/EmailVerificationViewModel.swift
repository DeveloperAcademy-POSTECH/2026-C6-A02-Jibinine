//
//  EmailVerificationViewModel.swift
//  BookPizza
//
//  Created by kosoobin on 10/13/26.
//

import Foundation
import Observation

/// 이메일 인증 대기 화면 상태와 로직
@Observable
final class EmailVerificationViewModel {
    /// 재발송 대기 시간 (Firebase가 짧은 시간에 여러 번 보내는 것을 막음)
    static let resendInterval = 60

    let email: String

    private(set) var isChecking = false
    /// 다시 보내기까지 남은 초 (0이면 보낼 수 있음)
    private(set) var resendCooldown = 0
    /// 알럿으로 보여줄 안내/에러 문구
    var alertMessage: String?

    private let authService: any AuthService
    private var cooldownTask: Task<Void, Never>?

    init(email: String, authService: any AuthService) {
        self.email = email
        self.authService = authService
    }

    // MARK: - 액션

    /// 인증 완료 여부 확인. 완료면 true (화면에서 session.refresh() 호출 → 프로필 설정으로)
    /// - showsMessage: 버튼으로 확인할 때만 "아직 안 됨" 알럿 표시 (앱 복귀 시 자동 확인은 조용히)
    func checkVerification(showsMessage: Bool) async -> Bool {
        guard !isChecking else { return false }
        isChecking = true
        defer { isChecking = false }

        do {
            let user = try await authService.reloadUser()
            if user.isEmailVerified { return true }
            if showsMessage {
                alertMessage = "아직 인증이 완료되지 않았어요. 메일함의 링크를 눌러 주세요."
            }
        } catch {
            if showsMessage { alertMessage = error.localizedDescription }
        }
        return false
    }

    /// 인증 메일 다시 보내기
    func resendMail() async {
        guard resendCooldown == 0 else { return }
        do {
            try await authService.sendEmailVerification()
            alertMessage = "인증 메일을 다시 보냈어요."
            startCooldown()
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    /// 다른 이메일로 가입하기: 방금 만든(인증 안 된) 계정을 지우고 처음으로
    /// - 삭제에 실패하면(오래된 로그인 등) 로그아웃만 한다.
    func discardAccount() async {
        do {
            try await authService.deleteAccount()
        } catch {
            try? await authService.signOut()
        }
    }

    /// 화면에 처음 들어왔을 때: 가입하면서 메일을 막 보냈으므로 대기 시간부터 시작
    func startCooldown(seconds: Int = EmailVerificationViewModel.resendInterval) {
        cooldownTask?.cancel()
        resendCooldown = seconds
        cooldownTask = Task { [weak self] in
            while let self, self.resendCooldown > 0 {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                self.resendCooldown -= 1
            }
        }
    }
}
