//
//  VoiceHelpCoordinator.swift
//  BookPizza
//
//  Created by kosoobin on 11/9/26.
//

import Foundation
import Observation
import UIKit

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
///
/// 명령 (읽기 화면에서 매직 탭)
///   "명령을 말해 주세요" → 신호음 → 듣기
///     ├ 도움말 → 설명
///     ├ 다음 / 이전 페이지 → 넘기기 (넘기면 VoiceOver가 새 페이지 본문을 바로 읽음, 못 넘기면 이유를 말함)
///     └ 못 알아들음 → 할 수 있는 말을 알려주며 한 번 더 묻기 → 그래도 없으면 다시 하는 방법 안내 후 끝
///
/// 계속 듣기 (읽기 화면이 떠 있는 동안, 온디바이스 인식만)
///   매직 탭 없이 "다음" / "이전" / "도움말"만 따로 말하면 바로 실행
///   위의 흐름(말하기·신호음 듣기)이 도는 동안은 잠깐 멈췄다가, 흐름이 끝나면 다시 듣는다
///   읽기 화면 시작 안내를 들려준 뒤부터, 마이크 권한이 이미 있을 때만 켠다. 처음 켤 때 한 번 소개한다
///
/// 읽기 화면의 매직 탭 (ReadingVoiceMode)
///   계속 듣기 켜짐 → 끄기 / 꺼짐 → 켜기 / 계속 듣기 못 하는 기기 → 명령 묻기 / 권한 없음 → 바로 설명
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
    /// 계속 듣기를 원하는 상태인지 (읽기 화면이 떠 있는 동안 true)
    @ObservationIgnored private var wantsContinuousListening = false
    /// 계속 듣기 작업. 흐름이 시작되면 멈추고(nil), 흐름이 끝나면 다시 시작한다
    @ObservationIgnored private var continuousTask: Task<Void, Never>?

    /// 읽기 화면에서 음성 명령을 어떻게 쓸 수 있는지 (매직 탭 동작과 다시 듣기 안내가 이걸로 갈린다)
    private enum ReadingVoiceMode {
        /// 계속 듣기 켜짐
        case continuous
        /// 사용자가 매직 탭으로 끔
        case off
        /// 기기가 온디바이스 인식을 못 해서 계속 듣기 불가 → 매직 탭으로 명령 묻기
        case commandPrompt
        /// 마이크·음성 인식 권한 없음 → 말로는 못 받으니 매직 탭은 바로 설명
        case helpOnly
    }

    private var readingVoiceMode: ReadingVoiceMode {
        guard listener.hasPermission else { return .helpOnly }
        guard listener.supportsContinuousListening(in: .current) else { return .commandPrompt }
        return progressStore.isContinuousListeningDisabled ? .off : .continuous
    }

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
        wantsContinuousListening = true
        resumeContinuousListening()
    }

    /// 읽기 화면이 사라질 때. 그사이 다른 읽기 화면이 등록했으면 건드리지 않는다
    func unregister(_ pageTurner: ReadingVoicePageTurner) {
        guard self.pageTurner === pageTurner else { return }
        self.pageTurner = nil
        VoiceHelpLog.debug("페이지 넘기기 해제")
        wantsContinuousListening = false
        stopContinuousListening()
    }

    // MARK: - 계속 듣기

    /// 계속 듣기를 (다시) 시작한다. 조건이 안 맞으면 아무것도 안 함
    /// - 읽기 화면이 떠 있고, VoiceOver가 켜져 있고, 다른 흐름이 돌고 있지 않을 때
    /// - 읽기 화면 시작 안내를 먼저 들려준다 (그 흐름에서 마이크 권한을 묻고, 끝나면 여기로 다시 온다)
    /// - 앱이 다시 앞으로 오거나 VoiceOver가 켜질 때도 불린다 (VoicePageTurnerModifier)
    func resumeContinuousListening() {
        guard wantsContinuousListening, continuousTask == nil, runTask == nil,
              pageTurner != nil, UIAccessibility.isVoiceOverRunning,
              progressStore.hasPlayedInvitation(for: .reading) else { return }
        guard readingVoiceMode == .continuous else {
            VoiceHelpLog.debug("계속 듣기: 시작하지 않음 (\(readingVoiceMode))")
            return
        }

        // 처음 켜는 거라면 한 번 소개하고, 소개가 끝나면(run 끝) 다시 여기로 와서 시작한다
        if !progressStore.hasIntroducedContinuousListening {
            progressStore.markContinuousListeningIntroduced()
            run { await self.say(self.phrases.continuousListeningIntro, queued: true) }
            return
        }

        let language = VoiceHelpLanguage.current
        continuousTask = Task { @MainActor in
            await self.listener.listenContinuously(
                for: [.nextPage, .previousPage, .help],
                language: language
            ) { command in
                self.handleContinuousCommand(command)
            }
            // 스스로 끝났으면(계속 실패 등) 비워 둔다. 멈춤(취소)으로 끝났으면 stop 쪽에서 이미 비웠다
            if !Task.isCancelled { self.continuousTask = nil }
        }
    }

    /// 계속 듣기를 멈춘다 (마이크도 놓는다)
    private func stopContinuousListening() {
        guard let continuousTask else { return }
        continuousTask.cancel()
        self.continuousTask = nil
        listener.stop()
    }

    /// 계속 듣기에서 알아들은 명령
    /// - 넘기기에 성공하면 말하지 않는다 (VoiceOver가 새 페이지 본문을 바로 읽음)
    /// - 말해야 하는 경우(첫·마지막 페이지, 도움말)는 흐름(run)으로 → 계속 듣기가 잠깐 멈췄다가 끝나면 다시 시작
    private func handleContinuousCommand(_ command: VoiceHelpCommand) {
        switch command {
        case .nextPage, .previousPage:
            let result = pageTurner?.turn(forward: command == .nextPage) ?? .unavailable
            guard result != .turned else { return }
            run { await self.say(self.pageTurnFailureMessage(for: result)) }
        case .help:
            run { await self.runExplanation(self.script(for: .reading)) }
        case .more, .stop:
            break
        }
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

    /// 매직 탭
    /// - 안내·신호음 듣기 중이면 멈춘다 (읽기 화면이면 계속 듣기는 다시 켜진다)
    /// - 읽기 화면: 음성 명령 끄기/켜기 (못 쓰는 기기·권한이면 명령 묻기 / 바로 설명)
    /// - 그 밖의 화면: 받을 명령이 도움말뿐이라 묻지 않고 바로 설명한다
    func toggleHelp(for context: VoiceHelpContext) {
        if isRunning {
            stopFlow()
            resumeContinuousListening()
            return
        }
        guard context == .reading, pageTurner != nil else {
            run { await self.runExplanation(self.script(for: context)) }
            return
        }

        switch readingVoiceMode {
        case .continuous:
            VoiceHelpLog.debug("음성 명령 끄기")
            progressStore.setContinuousListeningDisabled(true)
            run { await self.say(self.phrases.continuousListeningOffMessage) }
        case .off:
            VoiceHelpLog.debug("음성 명령 켜기")
            progressStore.setContinuousListeningDisabled(false)
            // 켰다는 말을 마치면 run이 끝나면서 계속 듣기가 시작된다
            run { await self.say(self.phrases.continuousListeningOnMessage) }
        case .commandPrompt:
            run { await self.runCommand(for: context) }
        case .helpOnly:
            run { await self.runExplanation(self.script(for: context)) }
        }
    }

    /// 흐름을 멈추고 마이크를 놓는다 (화면을 떠날 때 등)
    /// - 계속 듣기도 멈춘다. 읽기 화면이 떠 있으면 다음 흐름이 끝날 때 다시 시작된다
    func stop() {
        stopFlow()
        stopContinuousListening()
    }

    /// 말하기·신호음 듣기 흐름만 멈춘다
    private func stopFlow() {
        if runTask != nil { VoiceHelpLog.debug("멈춤") }
        runTask?.cancel()
        runTask = nil
        speaker.stop()
        listener.stop()
        phase = .idle
    }

    /// 이전 흐름을 멈추고 새 흐름을 시작한다 (한 번에 하나만)
    /// - 흐름이 도는 동안 계속 듣기는 쉰다 (마이크를 신호음 듣기가 써야 하고, 앱이 하는 말을 명령으로 듣지 않게)
    /// - 흐름이 끝나면 계속 듣기를 다시 시작한다
    private func run(_ flow: @escaping @MainActor () async -> Void) {
        stopContinuousListening()
        stopFlow()
        language = .current
        VoiceHelpLog.debug("언어: \(language)")
        runTask = Task { @MainActor in
            await flow()
            // 취소로 끝났으면 stop()이 이미 정리했으므로 건드리지 않는다
            guard !Task.isCancelled else { return }
            self.phase = .idle
            self.runTask = nil
            self.resumeContinuousListening()
        }
    }

    /// 이번 언어로 된 화면 대본
    private func script(for context: VoiceHelpContext) -> VoiceHelpScript {
        VoiceHelpScript.script(for: context, language: language)
    }

    /// 화면별 다시 듣기 안내 (읽기 화면은 음성 명령 상태에 따라 방법이 다르다)
    private func replayHint(for context: VoiceHelpContext) -> String {
        guard context == .reading else { return phrases.replayHint }
        switch readingVoiceMode {
        case .continuous: return phrases.readingReplayHint
        case .off: return phrases.readingReplayHintWhenOff
        case .commandPrompt: return phrases.readingCommandModeReplayHint
        case .helpOnly: return phrases.replayHint
        }
    }

    /// 말로 대답을 들을 수 없을 때 + 다시 듣는 방법
    private func voiceInputUnavailableMessage(for context: VoiceHelpContext) -> String {
        phrases.voiceInputUnavailableMessage + " " + replayHint(for: context)
    }

    // MARK: - 흐름

    /// 시작 안내 → "도움말" 듣기 → 설명
    private func runInvitation(_ script: VoiceHelpScript) async {
        // 화면에 막 들어와 VoiceOver가 상태 막대·탭 바·첫 요소를 읽는 중이면 끝날 때까지 기다린 뒤,
        // 그래도 읽고 있는 말이 있으면 끊지 않고 뒤에 줄 서서 말한다 → 안내가 묻히거나 겹치지 않게
        await speaker.waitForVoiceOverToSettle()
        await say(script.invitation, queued: true)

        // 권한은 안내를 들은 뒤에 묻는다: 왜 마이크가 필요한지 먼저 알고 허용할 수 있게
        guard await listener.requestPermission() else {
            VoiceHelpLog.debug("마이크·음성 인식 권한 없음")
            await say(voiceInputUnavailableMessage(for: script.context))
            return
        }

        switch await ask(allowed: [.help], retryPrompt: phrases.retryHelpPrompt) {
        case .command(.help):
            await runExplanation(script)
        case .unavailable:
            await say(voiceInputUnavailableMessage(for: script.context))
        default:
            await say(replayHint(for: script.context))
        }
    }

    /// 파트별 설명 (파트 사이마다 더 듣기 / 그만)
    private func runExplanation(_ script: VoiceHelpScript) async {
        for (index, part) in script.parts.enumerated() {
            guard !Task.isCancelled else { return }
            await say(part)

            let isLastPart = index == script.parts.count - 1
            if isLastPart {
                await say(phrases.finishedMessage + " " + replayHint(for: script.context))
                return
            }

            await say(phrases.continuePrompt)
            switch await ask(allowed: [.more, .stop], retryPrompt: phrases.retryContinuePrompt) {
            case .command(.more):
                continue
            case .unavailable:
                await say(voiceInputUnavailableMessage(for: script.context))
                return
            default:
                // "그만" 또는 두 번 물어도 대답이 없으면 그만한다
                await say(phrases.stoppedMessage + " " + replayHint(for: script.context))
                return
            }
        }
    }

    /// 읽기 화면 명령: "명령을 말해 주세요" → 도움말 / 다음 페이지 / 이전 페이지
    private func runCommand(for context: VoiceHelpContext) async {
        await say(phrases.commandPrompt)
        switch await ask(allowed: [.help, .nextPage, .previousPage], retryPrompt: phrases.retryCommandPrompt) {
        case .command(.help):
            await runExplanation(script(for: context))
        case .command(.nextPage):
            await turnPage(forward: true)
        case .command(.previousPage):
            await turnPage(forward: false)
        case .unavailable:
            await say(voiceInputUnavailableMessage(for: context))
        default:
            await say(replayHint(for: context))
        }
    }

    /// 페이지 넘기기
    /// - 넘겼으면 아무 말도 하지 않는다: VoiceOver가 새 페이지 본문 첫 문단으로 가서 바로 읽기 시작한다
    /// - 못 넘겼으면 이유를 짧게 말한다
    private func turnPage(forward: Bool) async {
        guard !Task.isCancelled else { return }
        let result = pageTurner?.turn(forward: forward) ?? .unavailable
        guard result != .turned else { return }
        await say(pageTurnFailureMessage(for: result))
    }

    /// 못 넘긴 이유
    private func pageTurnFailureMessage(for result: ReadingVoicePageTurnResult) -> String {
        switch result {
        case .firstPage: phrases.firstPageMessage
        case .lastPage: phrases.lastPageMessage
        case .turned, .unavailable: phrases.pageTurnUnavailableMessage
        }
    }

    // MARK: - 한 단계씩

    /// 말하기 (상태를 speaking으로)
    /// - queued: VoiceOver가 읽고 있는 말을 끊지 않고 뒤에 줄 선다 (자동으로 시작하는 안내용)
    private func say(_ text: String, queued: Bool = false) async {
        guard !Task.isCancelled else { return }
        phase = .speaking
        await speaker.speak(text, language: language, queued: queued)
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
