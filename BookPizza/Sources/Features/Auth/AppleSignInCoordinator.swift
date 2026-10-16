//
//  AppleSignInCoordinator.swift
//  BookPizza
//
//  Created by kosoobin on 10/13/26.
//

import AuthenticationServices
import CryptoKit
import UIKit

/// Sign in with Apple 창을 띄우고, Firebase 로그인에 필요한 idToken + nonce를 받아온다.
///
/// 흐름: nonce 생성 → (SHA256 해시를 Apple에 전달) → Apple 로그인 창 → idToken 수신
///      → (원본 nonce와 함께 Firebase에 전달) → Firebase가 둘을 비교해서 검증
final class AppleSignInCoordinator: NSObject {
    struct Credential {
        let idToken: String
        /// 해시하지 않은 원본 nonce (Firebase에 전달)
        let nonce: String
        /// 탈퇴 시 Apple 토큰 철회에 사용
        let authorizationCode: String?
    }

    enum SignInError: Error {
        /// 사용자가 Apple 로그인 창을 닫음 (에러 알럿 띄우지 않음)
        case canceled
        case failed
    }

    private var continuation: CheckedContinuation<Credential, Error>?
    private var currentNonce: String?

    /// Apple 로그인 창을 띄우고 결과를 기다린다.
    func signIn() async throws -> Credential {
        let nonce = Self.makeNonce()
        currentNonce = nonce

        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.email] // 닉네임은 프로필 설정에서 받으므로 이름은 요청하지 않음
        request.nonce = Self.sha256(nonce)

        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self

        // delegate 콜백 방식 → async/await로 바꾸기
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            controller.performRequests()
        }
    }

    // MARK: - nonce

    /// 재전송 공격을 막기 위한 1회용 랜덤 문자열
    private static func makeNonce(length: Int = 32) -> String {
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        return String((0..<length).map { _ in charset.randomElement()! })
    }

    private static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    private func finish(with result: Result<Credential, Error>) {
        continuation?.resume(with: result)
        continuation = nil
        currentNonce = nil
    }
}

// MARK: - ASAuthorizationControllerDelegate

extension AppleSignInCoordinator: ASAuthorizationControllerDelegate {
    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        guard
            let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
            let tokenData = credential.identityToken,
            let idToken = String(data: tokenData, encoding: .utf8),
            let nonce = currentNonce
        else {
            finish(with: .failure(SignInError.failed))
            return
        }
        let authorizationCode = credential.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
        finish(with: .success(Credential(idToken: idToken, nonce: nonce, authorizationCode: authorizationCode)))
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        let isCanceled = (error as? ASAuthorizationError)?.code == .canceled
        finish(with: .failure(isCanceled ? SignInError.canceled : SignInError.failed))
    }
}

// MARK: - 로그인 창을 띄울 화면 지정

extension AppleSignInCoordinator: ASAuthorizationControllerPresentationContextProviding {
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow } ?? UIWindow()
    }
}
