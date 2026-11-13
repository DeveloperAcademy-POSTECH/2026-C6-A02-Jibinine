//
//  OpenNotificationAction.swift
//  BookPizza
//
//  Created by kosoobin on 11/13/26.
//

import SwiftUI

/// 알림 목록에서 알림을 눌렀을 때 그 방·대화로 이동하는 동작
/// - 알림 버튼은 여러 탭에 있어서, 이동 방법은 버튼이 아니라 바깥에서 정해 내려준다
///   - 앱 기본: MainTabView가 교환독서 탭으로 옮겨서 연다
///   - 홈처럼 자기 화면 안에서 열 탭은 이 값을 덮어써서 자기 경로로 연다
/// - Environment 기본값은 아무것도 안 함 (프리뷰 등 MainTabView 밖)
nonisolated struct OpenNotificationAction: Sendable {
    private let action: @MainActor @Sendable (HomeNotificationDestination) -> Void

    init(_ action: @escaping @MainActor @Sendable (HomeNotificationDestination) -> Void) {
        self.action = action
    }

    @MainActor
    func callAsFunction(_ destination: HomeNotificationDestination) {
        action(destination)
    }
}

private nonisolated struct OpenNotificationActionKey: EnvironmentKey {
    static let defaultValue = OpenNotificationAction { _ in }
}

extension EnvironmentValues {
    var openNotification: OpenNotificationAction {
        get { self[OpenNotificationActionKey.self] }
        set { self[OpenNotificationActionKey.self] = newValue }
    }
}
