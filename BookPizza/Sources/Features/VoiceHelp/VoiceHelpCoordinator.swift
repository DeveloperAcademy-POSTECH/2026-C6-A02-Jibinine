//
//  VoiceHelpCoordinator.swift
//  BookPizza
//
//  Created by kosoobin on 11/9/26.
//

import Foundation
import Observation

/// 음성 도움말의 전체 흐름 담당 (말하기 + 신호음 + 듣기를 순서대로 이어 붙인다)
///
/// 시작 안내 (처음 들어온 사용자, 자동)
///   안내 → 신호음 → "도움말" 듣기 ─ 알아들음 → 설명
///                                 └ 못 알아들음 → 한 번 더 묻기 → 그래도 없으면 다시 듣는 방법 안내 후 끝
///
/// 설명 (파트마다)
///   파트 읽기 → (마지막이면 끝) → "더 듣기 / 그만" 묻기 → 신호음 → 듣기
///     ├ 더 듣기 → 다음 파트
///     ├ 그만 → "그만할게요" 후 끝
///     └ 못 알아들음 → 한 번 더 묻기 → 그래도 없으면 그만
@MainActor
@Observable
final class VoiceHelpCoordinator {
    /// 지금 하고 있는 일 (화면에서 상태를 보여주거나 매직 탭 동작을 정할 때 사용)
    enum Phase: Equatable {
        case idle
        /// 앱이 말하는 중
        case speaking
        /// 신호음 뒤 사용자의 말을 듣는 중
        case listening
    }

    private(set) var phase: Phase = .idle
    var isRunning: Bool { phase != .idle }

    @ObservationIgnored private let speaker: VoiceHelpSpeaker
    @ObservationIgnored private let listener: VoiceCommandListener
    @ObservationIgnored private let progressStore: VoiceHelpProgressStore
    /// 지금 돌고 있는 흐름. 새로 시작하거나 멈추면 취소한다
    @ObservationIgnored private var runTask: Task<Void, Never>?
    /// 이번 흐름에서 쓰는 언어. 흐름을 시작할 때마다 기기 언어로 다시 정한다
    /// (도중에 바뀌지 않게, 한 흐름 안에서는 같은 언어로 말하고 듣는다)
    @ObservationIgnored private var language: VoiceHelpLanguage = .current
    /// 이번 언어의 공통 안내 문구
    private var phrases: VoiceHelpPhrases { .phrases(for: language) }
    /// 지금 떠 있는 읽기 화면의 페이지 넘기기 (읽기 화면이 없으면 nil)
    /// - weak: 읽기 화면이 사라지면 같이 사라지게 (진행자가 붙잡고 있지 않는다)
    @ObservationIgnored private(set) weak var pageTurner: ReadingVoicePageTurner?

    /// - speaker, listener: nil이면 여기서 새로 만든다
    ///   기본값 자리(`= VoiceHelpSpeaker()`)에 바로 쓰면 그 식이 MainActor 밖에서 계산돼서 컴파일 에러가 난다
    ///   ("Call to main actor-isolated initializer in a synchronous nonisolated context")
    ///   → 기본값은 nil로 두고, MainActor인 init 본문 안에서 만든다
    init(
        speaker: VoiceHelpSpeaker? = nil,
        listener: VoiceCommandListener? = nil,
        progressStore: VoiceHelpProgressStore = VoiceHelpProgressStore()
    ) {
        self.speaker = speaker ?? VoiceHelpSpeaker()
        self.listener = listener ?? VoiceCommandListener()
        self.progressStore = progressStore
    }

    // MARK: - 읽기 화면 연결

    /// 읽기 화면이 나타날 때 (.voicePageTurner)
    func register(_ pageTurner: ReadingVoicePageTurner) {
        self.pageTurner = pageTurner
        VoiceHelpLog.debug("페이지 넘기기 등록")
    }

    /// 읽기 화면이 사라질 때. 그사이 다른 읽기 화면이 등록했으면 건드리지 않는다
    func unregister(_ pageTurner: ReadingVoicePageTurner) {
        guard self.pageTurner === pageTurner else { return }
        self.pageTurner = nil
        VoiceHelpLog.debug("페이지 넘기기 해제")
    }

    // MARK: - 시작·멈춤

    /// 처음 들어온 화면이면 시작 안내를 자동으로 들려준다 (이미 들려줬으면 아무것도 안 함)
    /// - 시작하는 순간 "들려줬다"고 기록한다: 중간에 앱을 꺼도 다음에 또 자동으로 나오지 않게 (다시 듣기는 매직 탭)
    func startInvitationIfNeeded(for context: VoiceHelpContext) {
        guard !progressStore.hasPlayedInvitation(for: context) else {
            VoiceHelpLog.debug("\(context) 시작 안내: 이미 들려줌 → 건너뜀")
            return
        }
        VoiceHelpLog.debug("\(context) 시작 안내 시작")
        progressStore.markInvitationPlayed(for: context)
        run { await self.runInvitation(self.script(for: context)) }
    }

    /// 매직 탭: 묻지 않고 바로 이 화면 설명을 들려준다. 이미 돌고 있으면 멈춘다
    func toggleHelp(for context: VoiceHelpContext) {
        if isRunning {
            stop()
        } else {
            run { await self.runExplanation(self.script(for: context)) }
        }
    }

    /// 흐름을 멈추고 마이크를 놓는다 (화면을 떠날 때 등)
    func stop() {
        if runTask != nil { VoiceHelpLog.debug("멈춤") }
        runTask?.cancel()
        runTask = nil
        speaker.stop()
        listener.stop()
        phase = .idle
    }

    /// 이전 흐름을 멈추고 새 흐름을 시작한다 (한 번에 하나만)
    private func run(_ flow: @escaping @MainActor () async -> Void) {
        stop()
        language = .current
        VoiceHelpLog.debug("언어: \(language)")
        runTask = Task { @MainActor in
            await flow()
            // 취소로 끝났으면 stop()이 이미 정리했으므로 건드리지 않는다
            if !Task.isCancelled { self.phase = .idle }
        }
    }

    /// 이번 언어로 된 화면 대본
    private func script(for context: VoiceHelpContext) -> VoiceHelpScript {
        VoiceHelpScript.script(for: context, language: language)
    }

    // MARK: - 흐름

    /// 시작 안내 → "도움말" 듣기 → 설명
    private func runInvitation(_ script: VoiceHelpScript) async {
        await say(script.invitation)

        // 권한은 안내를 들은 뒤에 묻는다: 왜 마이크가 필요한지 먼저 알고 허용할 수 있게
        guard await listener.requestPermission() else {
            VoiceHelpLog.debug("마이크·음성 인식 권한 없음")
            await say(phrases.voiceInputUnavailableMessage)
            return
        }

        switch await ask(allowed: [.help], retryPrompt: phrases.retryHelpPrompt) {
        case .command(.help):
            await runExplanation(script)
        case .unavailable:
            await say(phrases.voiceInputUnavailableMessage)
        default:
            await say(phrases.replayHint)
        }
    }

    /// 파트별 설명 (파트 사이마다 더 듣기 / 그만)
    private func runExplanation(_ script: VoiceHelpScript) async {
        for (index, part) in script.parts.enumerated() {
            guard !Task.isCancelled else { return }
            await say(part)

            let isLastPart = index == script.parts.count - 1
            if isLastPart {
                await say(phrases.finishedMessage + " " + phrases.replayHint)
                return
            }

            await say(phrases.continuePrompt)
            switch await ask(allowed: [.more, .stop], retryPrompt: phrases.retryContinuePrompt) {
            case .command(.more):
                continue
            case .unavailable:
                await say(phrases.voiceInputUnavailableMessage)
                return
            default:
                // "그만" 또는 두 번 물어도 대답이 없으면 그만한다
                await say(phrases.stoppedMessage + " " + phrases.replayHint)
                return
            }
        }
    }

    // MARK: - 한 단계씩

    /// 말하기 (상태를 speaking으로)
    private func say(_ text: String) async {
        guard !Task.isCancelled else { return }
        phase = .speaking
        await speaker.speak(text, language: language)
    }

    /// 신호음 → 듣기. 못 알아들으면 retryPrompt로 한 번 더 묻는다
    /// - 마이크 권한은 runInvitation에서 받았다고 가정한다 (매직 탭으로 바로 설명할 때는 여기서 확인)
    private func ask(
        allowed: Set<VoiceHelpCommand>,
        retryPrompt: String
    ) async -> VoiceCommandListener.ListenResult {
        guard await listener.requestPermission() else { return .unavailable }

        for attempt in 0..<2 {
            guard !Task.isCancelled else { return .noCommand }
            if attempt > 0 {
                await say(retryPrompt)
            }
            await speaker.playListeningTone()
            phase = .listening
            let result = await listener.listen(for: allowed, language: language)
            if result != .noCommand { return result }
        }
        return .noCommand
    }
}
