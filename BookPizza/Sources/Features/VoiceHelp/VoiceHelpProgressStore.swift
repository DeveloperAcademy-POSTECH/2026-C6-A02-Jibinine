//
//  VoiceHelpProgressStore.swift
//  BookPizza
//
//  Created by kosoobin on 11/9/26.
//

import Foundation

/// 음성 도움말 안내를 이미 들려줬는지 (이 기기에 저장)
/// - 처음 쓰는 사용자에게만 자동으로 안내하기 위한 기록
/// - 화면(VoiceHelpContext)마다 따로 기록한다: 첫 화면 안내를 들었어도 읽는 화면 안내는 처음 들어갈 때 한 번 들려준다
nonisolated struct VoiceHelpProgressStore {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// 이 화면의 시작 안내를 이미 들려줬는지
    func hasPlayedInvitation(for context: VoiceHelpContext) -> Bool {
        defaults.bool(forKey: key(context))
    }

    /// 시작 안내를 들려줬다고 기록 (다음부터는 자동으로 안내하지 않음)
    func markInvitationPlayed(for context: VoiceHelpContext) {
        defaults.set(true, forKey: key(context))
    }

    /// 테스트·디버그용: 다시 처음 사용자처럼 안내받기
    func reset() {
        for context in VoiceHelpContext.allCases {
            defaults.removeObject(forKey: key(context))
        }
    }

    private func key(_ context: VoiceHelpContext) -> String {
        "voiceHelp.invitationPlayed.\(context.rawValue)"
    }
}
