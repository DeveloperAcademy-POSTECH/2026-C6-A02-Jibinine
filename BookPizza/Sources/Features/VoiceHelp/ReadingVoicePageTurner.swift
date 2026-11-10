//
//  ReadingVoicePageTurner.swift
//  BookPizza
//
//  Created by kosoobin on 11/10/26.
//

import SwiftUI

/// 음성 명령으로 페이지를 넘긴 결과
nonisolated enum ReadingVoicePageTurnResult: Sendable {
    /// 넘겼다 (VoiceOver 초점이 새 페이지 본문으로 가서 바로 읽기 시작)
    case turned
    /// 첫 페이지라 이전으로 못 넘김
    case firstPage
    /// 마지막 페이지라 다음으로 못 넘김
    case lastPage
    /// 지금은 넘길 수 없음 (필기 중, 넘기는 중, 리더가 아직 준비 안 됨 등)
    case unavailable
}

/// 음성 명령("다음 페이지")과 책 리더(UIKit)를 이어 주는 연결 고리
/// - 읽기 화면(ReadingView)이 하나 만들어서 두 군데에 건넨다
///   1) 리더(EPUBReaderView)에 → 리더가 만들어질 때 "페이지 넘기는 방법"을 넣어 둔다 (connect)
///   2) 음성 도움말 진행자에 (.voicePageTurner) → "다음 페이지"를 들으면 turn(forward:)을 부른다
/// - 그래서 음성 도움말은 리더 코드를 몰라도 되고, 리더는 음성 도움말 코드를 몰라도 된다
@MainActor
final class ReadingVoicePageTurner {
    private var turnPage: (@MainActor (Bool) -> ReadingVoicePageTurnResult)?

    /// 리더가 만들어질 때 부른다 (한 쪽/두 쪽 보기 전환 등으로 리더가 다시 만들어지면 새 방법으로 바뀐다)
    func connect(_ turnPage: @escaping @MainActor (Bool) -> ReadingVoicePageTurnResult) {
        self.turnPage = turnPage
    }

    /// - forward: true면 다음 페이지, false면 이전 페이지
    func turn(forward: Bool) -> ReadingVoicePageTurnResult {
        guard let turnPage else {
            VoiceHelpLog.debug("페이지 넘기기: 리더가 아직 연결되지 않음")
            return .unavailable
        }
        let result = turnPage(forward)
        VoiceHelpLog.debug("페이지 넘기기(\(forward ? "다음" : "이전")): \(result)")
        return result
    }
}

// MARK: - 진행자에 등록

/// 읽기 화면이 떠 있는 동안 음성 도움말 진행자에 페이지 넘기기를 등록한다
/// - 등록되면 진행자가 계속 듣기(음성 명령)를 시작한다
/// - 앱이 다시 앞으로 오거나 VoiceOver가 켜지면 계속 듣기를 다시 켜고, VoiceOver가 꺼지면 멈춘다
///   (백그라운드로 갈 때 멈추는 건 .voiceHelp 쪽에서 한다)
private struct VoicePageTurnerModifier: ViewModifier {
    let pageTurner: ReadingVoicePageTurner

    /// RootView가 내려주는 진행자 (프리뷰에서는 nil)
    @Environment(VoiceHelpCoordinator.self) private var coordinator: VoiceHelpCoordinator?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverEnabled

    func body(content: Content) -> some View {
        content
            .onAppear { coordinator?.register(pageTurner) }
            .onDisappear { coordinator?.unregister(pageTurner) }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { coordinator?.resumeContinuousListening() }
            }
            .onChange(of: isVoiceOverEnabled) { _, isEnabled in
                // VoiceOver를 끄면 마이크도 끈다 (음성 명령은 VoiceOver 사용자용)
                if isEnabled {
                    coordinator?.resumeContinuousListening()
                } else {
                    coordinator?.stop()
                }
            }
    }
}

extension View {
    /// 이 화면에서 음성 명령 "다음 페이지 / 이전 페이지"를 쓸 수 있게 한다
    func voicePageTurner(_ pageTurner: ReadingVoicePageTurner) -> some View {
        modifier(VoicePageTurnerModifier(pageTurner: pageTurner))
    }
}
