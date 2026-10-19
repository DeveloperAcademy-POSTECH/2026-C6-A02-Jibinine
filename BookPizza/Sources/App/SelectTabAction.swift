//
//  SelectTabAction.swift
//  BookPizza
//
//  Created by kosoobin on 10/18/26.
//

import SwiftUI

/// 다른 탭으로 이동하는 동작 (예: 마이페이지 "책 살펴보기" → 책장 탭)
/// - MainTabView가 실제 동작(selectedTab 변경)을 넣어서 내려줌
/// - 사용: @Environment(\.selectTab) private var selectTab → selectTab(.bookcase)
/// - Environment 기본값은 어느 스레드에서든 만들어질 수 있어서 nonisolated + Sendable로 선언
///   (실제 탭 변경은 화면 상태라서 @MainActor에서만 실행)
nonisolated struct SelectTabAction: Sendable {
    // 여기서 실행 내용이 selectedTab = tab, 즉 화면 상태(@State)를 바꾸는 일이라서 이 함수는 메인 스레드에서만 실행되어야 함 => @MainActor
    private let action: @MainActor @Sendable (AppTab) -> Void

    init(_ action: @escaping @MainActor @Sendable (AppTab) -> Void) {
        self.action = action
    }

    /// selectTab(.bookcase)처럼 함수처럼 호출할 수 있게 해줌
    @MainActor
    func callAsFunction(_ tab: AppTab) { // 인스턴스를 함수처럼 호출 가능
        action(tab)
    }
}

/// @Environment(\.selectTab)로 꺼내 쓸 수 있게 등록. 기본값은 아무것도 안 함 (프리뷰 등 MainTabView 밖)
// EnvironmentKey: Environment 사전에 넣을 열쇠와 기본값
private nonisolated struct SelectTabActionKey: EnvironmentKey {
    static let defaultValue = SelectTabAction { _ in }
}

extension EnvironmentValues {
    var selectTab: SelectTabAction {
        get { self[SelectTabActionKey.self] }
        set { self[SelectTabActionKey.self] = newValue }
    }
}
