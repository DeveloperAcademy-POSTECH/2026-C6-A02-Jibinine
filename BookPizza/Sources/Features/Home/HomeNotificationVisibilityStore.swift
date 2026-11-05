//
//  HomeNotificationVisibilityStore.swift
//  BookPizza
//
//  Created by JISEOK SONG on 11/4/26.
//

import Foundation

/// 이 기기에서 홈 목록에 숨긴 알림 ID. 서버 알림과 읽음 상태는 변경하지 않는다.
nonisolated struct HomeNotificationVisibilityStore {
    private let defaults: UserDefaults?

    init(defaults: UserDefaults? = .standard) {
        self.defaults = defaults
    }

    func hiddenIDs(userId: String) -> Set<String> {
        Set(defaults?.stringArray(forKey: key(userId)) ?? [])
    }

    func hide(ids: Set<String>, userId: String) {
        let hidden = hiddenIDs(userId: userId).union(ids)
        defaults?.set(hidden.sorted(), forKey: key(userId))
    }

    private func key(_ userId: String) -> String {
        // 같은 기기에서 다른 계정으로 로그인해도 숨김 내역이 섞이지 않도록 분리한다.
        "home.hiddenNotificationIDs.\(userId)"
    }
}
