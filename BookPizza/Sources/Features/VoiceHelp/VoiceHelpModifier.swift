//
//  VoiceHelpModifier.swift
//  BookPizza
//
//  Created by kosoobin on 11/9/26.
//

import SwiftUI

/// 화면에 음성 도움말을 붙이는 modifier
/// - VoiceOver가 켜져 있고 이 화면에 처음 들어왔으면 → 시작 안내를 자동으로 들려준다
/// - 매직 탭(두 손가락 두 번 탭) → 이 화면 설명을 바로 들려준다 / 진행 중이면 멈춘다
/// - 앱이 백그라운드로 가거나 화면을 떠나면 → 멈추고 마이크를 놓는다
private struct VoiceHelpModifier: ViewModifier {
    let context: VoiceHelpContext
    /// false인 동안은 자동 안내를 시작하지 않는다 (예: 로그인 상태를 확인하는 로딩 중)
    let isEnabled: Bool

    /// 앱 단위로 하나만 있는 진행자 (RootView가 환경값으로 내려줌. 프리뷰에서는 nil)
    @Environment(VoiceHelpCoordinator.self) private var coordinator: VoiceHelpCoordinator?
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverEnabled
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            // 매직 탭은 VoiceOver 제스처라 VoiceOver가 켜져 있을 때만 들어온다
            .accessibilityAction(.magicTap) {
                coordinator?.toggleHelp(for: context)
            }
            // VoiceOver가 켜지는 순간 / 화면이 준비되는 순간에 자동 안내를 확인한다
            .task(id: isVoiceOverEnabled && isEnabled) {
                VoiceHelpLog.debug("\(context) 화면: VoiceOver \(isVoiceOverEnabled), 준비됨 \(isEnabled), 진행자 \(coordinator != nil)")
                guard isVoiceOverEnabled, isEnabled, let coordinator else { return }
                // 화면에 들어오면 VoiceOver가 먼저 화면 이름·탭 바·첫 요소를 읽는다 → 그게 끝날 시간을 준다
                // (그래도 겹쳐서 끊기면 VoiceHelpSpeaker가 다시 읽는다)
                try? await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled else { return }
                coordinator.startInvitationIfNeeded(for: context)
            }
            .onChange(of: scenePhase) { _, phase in
                // 다른 앱으로 나가면 말하기·듣기를 멈춘다 (백그라운드에서 마이크가 켜져 있지 않게)
                if phase != .active { coordinator?.stop() }
            }
            .onDisappear {
                VoiceHelpLog.debug("\(context) 화면 사라짐")
                coordinator?.stop()
            }
    }
}

extension View {
    /// 이 화면에 음성 도움말을 붙인다
    /// - context: 어떤 화면의 안내를 들려줄지 (.welcome, .reading)
    /// - isEnabled: false인 동안은 자동 안내를 미룬다
    func voiceHelp(_ context: VoiceHelpContext, isEnabled: Bool = true) -> some View {
        modifier(VoiceHelpModifier(context: context, isEnabled: isEnabled))
    }
}
