//
//  RequestAuthenticationAction.swift
//  BookPizza
//

import SwiftUI

/// Guest 화면에서 로그인 시작 화면을 열도록 앱의 상위 화면에 요청하는 동작입니다.
/// MainTabView 밖의 Preview에서는 기본 no-op으로 동작합니다.
nonisolated struct RequestAuthenticationAction: Sendable {
    private let action: @MainActor @Sendable () -> Void

    init(_ action: @escaping @MainActor @Sendable () -> Void) {
        self.action = action
    }

    @MainActor
    func callAsFunction() {
        action()
    }
}

private nonisolated struct RequestAuthenticationActionKey: EnvironmentKey {
    static let defaultValue = RequestAuthenticationAction {}
}

extension EnvironmentValues {
    var requestAuthentication: RequestAuthenticationAction {
        get { self[RequestAuthenticationActionKey.self] }
        set { self[RequestAuthenticationActionKey.self] = newValue }
    }
}
