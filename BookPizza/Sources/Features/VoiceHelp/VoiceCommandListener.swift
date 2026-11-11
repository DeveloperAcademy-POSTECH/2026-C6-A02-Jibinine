//
//  VoiceCommandListener.swift
//  BookPizza
//
//  Created by kosoobin on 11/9/26.
//

import AVFoundation
import Speech

/// 음성 도움말의 "듣기" 담당
/// - 마이크로 들은 말을 음성 인식(Speech)으로 글자로 바꾸고, 받을 수 있는 명령("도움말", "next page" 등)이 들리면 바로 돌려준다
/// - 언어는 부를 때 정한다: 기기 언어에 맞는 인식기(ko-KR / en-US)로 듣는다
/// - 듣는 방법 두 가지 (동시에 하나만)
///   - listen(): 신호음 뒤 한 번 듣기. 명령을 알아듣거나, 제한 시간이 지나거나, 실패할 때까지 기다린다
///   - listenContinuously(): 계속 듣기 (읽기 화면). 명령만 따로 말한 덩어리가 들릴 때마다 onCommand를 부른다
@MainActor
final class VoiceCommandListener {
    /// 한 번 들은 결과
    enum ListenResult: Equatable {
        /// 받을 수 있는 명령을 알아들음
        case command(VoiceHelpCommand)
        /// 제한 시간 동안 아무 명령도 못 알아들음 (말을 안 했거나, 다른 말을 함)
        case noCommand
        /// 권한이 없거나 음성 인식을 쓸 수 없음
        case unavailable
    }

    /// 언어별 음성 인식기 (처음 쓸 때 만들어 두고 다시 쓴다)
    /// - SFSpeechRecognizer는 언어 하나만 알아듣는다 → 한국어용(ko-KR), 영어용(en-US)을 따로 만든다
    /// - 기기·설정에 따라 그 언어 인식기를 만들 수 없으면 nil
    private var recognizers: [VoiceHelpLanguage: SFSpeechRecognizer] = [:]
    private let audioEngine = AVAudioEngine()
    /// 마이크 소리를 "지금의" 인식 요청에 넘겨주는 통로
    /// - 계속 듣기에서는 마이크는 켜 둔 채로 인식 요청만 갈아 끼운다
    private let feeder = RecognitionRequestFeeder()
    /// 지금 듣고 있는 한 번의 듣기
    private var session: ListeningSession?
    /// 계속 듣기에서 지금 받고 있는 말 한 덩어리
    private var utterance: UtteranceSession?
    /// 지금 마이크를 쓰는 듣기의 번호. stop()하면 바뀐다
    /// → 이미 멈춘 계속 듣기가 뒤늦게 끝나면서 다음 듣기의 마이크를 꺼 버리지 않게 확인하는 용도
    private var listeningID = UUID()
    /// 온디바이스 인식이 아무 글자도 못 주고 실패한 적이 있는 언어 → 그 언어는 다음부터 서버 인식을 허용한다
    /// (기기에 그 언어의 온디바이스 인식 모델이 없거나 준비되지 않은 경우. 언어마다 모델이 따로라서 언어별로 기억)
    private var onDeviceRecognitionFailedLanguages: Set<VoiceHelpLanguage> = []

    /// 이 언어의 음성 인식기 (없으면 만들어서 기억)
    private func speechRecognizer(for language: VoiceHelpLanguage) -> SFSpeechRecognizer? {
        if let recognizer = recognizers[language] { return recognizer }
        let recognizer = SFSpeechRecognizer(locale: Locale(identifier: language.localeIdentifier))
        recognizers[language] = recognizer
        return recognizer
    }

    // MARK: - 권한

    /// 음성 인식 + 마이크 권한을 요청한다 (이미 정해졌으면 묻지 않고 결과만 돌려줌)
    /// - 둘 중 하나라도 거부하면 false → 음성 도움말 대신 매직 탭으로만 이용
    func requestPermission() async -> Bool {
        let speechStatus = await Self.requestSpeechAuthorization()
        guard speechStatus == .authorized else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }

    /// 권한을 이미 받았는지 (묻지 않고 지금 상태만 확인)
    /// - 계속 듣기는 화면에 들어오자마자 권한 팝업을 띄우지 않으려고, 이미 허용된 경우에만 시작한다
    var hasPermission: Bool {
        SFSpeechRecognizer.authorizationStatus() == .authorized
            && AVAudioApplication.shared.recordPermission == .granted
    }

    /// 음성 인식 권한 요청은 콜백이 백그라운드에서 와서, nonisolated로 감싸 async로 바꾼다
    nonisolated private static func requestSpeechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
    }

    // MARK: - 듣기

    /// 지금 받을 수 있는 명령(allowed) 중 하나가 들릴 때까지 듣는다
    /// - timeout: 이 시간 안에 못 알아들으면 .noCommand
    /// - 부른 Task가 취소되면 바로 듣기를 멈추고 .noCommand
    func listen(
        for allowed: Set<VoiceHelpCommand>,
        language: VoiceHelpLanguage,
        timeout: Duration = .seconds(7)
    ) async -> ListenResult {
        stop() // 이전 듣기가 남아 있으면 정리
        guard !Task.isCancelled else { return .noCommand }
        guard let recognizer = speechRecognizer(for: language), recognizer.isAvailable else {
            VoiceHelpLog.debug("\(language.localeIdentifier) 음성 인식기를 쓸 수 없음")
            return .unavailable
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true // 말하는 도중에도 결과를 받아 "도움말"이 들리는 즉시 반응
        // 지금 받을 명령의 표현을 미리 알려준다 → "도움말", "그만" 같은 짧은 말을 더 잘 알아듣는다
        request.contextualStrings = allowed.flatMap { $0.spokenPhrases(in: language) }
        // 긴 받아쓰기가 아니라 짧은 대답이라는 힌트
        request.taskHint = .confirmation
        // 가능하면 음성을 서버로 보내지 않고 기기 안에서 인식. 한 번 실패했으면 서버 인식도 허용
        let usesOnDevice = recognizer.supportsOnDeviceRecognition && !onDeviceRecognitionFailedLanguages.contains(language)
        request.requiresOnDeviceRecognition = usesOnDevice
        VoiceHelpLog.debug("듣기 시작 \(allowed) / \(language.localeIdentifier) / 온디바이스 지원: \(recognizer.supportsOnDeviceRecognition), 온디바이스로 인식: \(usesOnDevice)")

        do {
            feeder.setRequest(request)
            try startAudio()
        } catch {
            VoiceHelpLog.debug("마이크 시작 실패: \(error)")
            stopAudio()
            return .unavailable
        }

        let session = ListeningSession(allowed: allowed, language: language, counter: bufferCounter)
        self.session = session

        let result = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                session.start(continuation: continuation)

                session.task = recognizer.recognitionTask(
                    with: request,
                    resultHandler: Self.makeResultHandler(session: session)
                )

                Task { @MainActor in
                    try? await Task.sleep(for: timeout)
                    session.finish(.noCommand)
                }
            }
        } onCancel: {
            Task { @MainActor in session.finish(.noCommand) }
        }

        // 온디바이스로 들었는데 글자를 한 번도 못 받고 오류로 끝났으면, 다음 듣기부터 서버 인식을 허용한다
        if usesOnDevice, session.errorDescription != nil, !session.receivedTranscript {
            onDeviceRecognitionFailedLanguages.insert(language)
            VoiceHelpLog.debug("\(language.localeIdentifier) 온디바이스 인식 실패 → 다음부터 서버 인식 허용")
        }
        stop()
        VoiceHelpLog.debug("듣기 결과: \(result) / 마이크 소리 받음: \(session.bufferCounter.count)조각 / 오류: \(session.errorDescription ?? "없음")")
        return result
    }

    /// 듣기를 멈추고 마이크를 놓아준다 (한 번 듣기, 계속 듣기 모두)
    func stop() {
        listeningID = UUID()
        session?.finish(.noCommand)
        session = nil
        utterance?.finish(discarding: true)
        utterance = nil
        stopAudio()
    }

    // MARK: - 오디오

    /// 마이크 소리를 음성 인식 요청에 흘려보낸다
    /// - playAndRecord: 듣는 동안에도 VoiceOver·시스템 소리가 나올 수 있게 (음성 메모 녹음과 같은 설정)
    /// 이번 듣기에서 마이크 소리 조각을 몇 개 받았는지 (디버그: 마이크가 실제로 들어오는지 확인)
    private var bufferCounter = BufferCounter()

    private func startAudio() throws {
        bufferCounter = BufferCounter()
        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.playAndRecord, mode: .default, options: .defaultToSpeaker)
        try audioSession.setActive(true, options: .notifyOthersOnDeactivation)

        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.removeTap(onBus: 0)
        VoiceHelpLog.debug("마이크 형식: \(format.sampleRate)Hz, \(format.channelCount)채널")
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.makeTapBlock(feeder: feeder, counter: bufferCounter))

        audioEngine.prepare()
        try audioEngine.start()
    }

    private func stopAudio() {
        feeder.setRequest(nil)
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.inputNode.removeTap(onBus: 0)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: - 백그라운드에서 불리는 클로저

    /// 마이크 소리 조각(buffer)을 음성 인식에 넘기는 클로저
    /// - 오디오 전용 스레드에서 불린다 → MainActor 클래스 안에서 바로 만들면 "메인 스레드 전용" 클로저로 취급될 수 있어서,
    ///   nonisolated 함수에서 만들어 어느 스레드에서 불려도 안전하게 한다
    nonisolated private static func makeTapBlock(
        feeder: RecognitionRequestFeeder,
        counter: BufferCounter
    ) -> AVAudioNodeTapBlock {
        { buffer, _ in
            feeder.append(buffer)
            counter.increment()
        }
    }

    /// 음성 인식 결과를 받는 클로저 (결과는 메인 스레드로 넘겨서 처리)
    nonisolated private static func makeResultHandler(
        session: ListeningSession
    ) -> (SFSpeechRecognitionResult?, Error?) -> Void {
        { result, error in
            let transcript = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let errorDescription = error.map { error in
                let nsError = error as NSError
                return "\(nsError.domain) \(nsError.code) \(nsError.localizedDescription)"
            }
            Task { @MainActor in
                session.receive(transcript: transcript, isFinal: isFinal, errorDescription: errorDescription)
            }
        }
    }
}

// MARK: - 계속 듣기

extension VoiceCommandListener {
    /// 이 언어로 계속 듣기를 할 수 있는지 (기기 안에서 인식할 수 있어야 한다)
    /// - 계속 듣기는 책을 읽는 내내 마이크가 켜져 있어서, 서버 인식이면 VoiceOver가 읽는 본문까지 서버로 가게 된다 → 온디바이스만 쓴다
    func supportsContinuousListening(in language: VoiceHelpLanguage) -> Bool {
        guard let recognizer = speechRecognizer(for: language) else { return false }
        return recognizer.isAvailable && recognizer.supportsOnDeviceRecognition
    }

    /// 계속 듣기: 부른 Task가 취소되거나 stop()될 때까지 듣는다
    /// - 들리는 말을 "한 덩어리"씩 끊는다: 글자가 silence 동안 안 바뀌면 한 덩어리가 끝난 것
    /// - 덩어리 전체가 명령과 똑같을 때만 onCommand를 부른다 ("다음" O, "다음 날 아침에…" X)
    ///   → VoiceOver가 읽는 본문 소리가 마이크로 들어와도 문장이라서 명령으로 잡히지 않는다
    /// - 인식 요청 하나는 1분 정도까지만 쓸 수 있어서, 덩어리가 끝나거나 50초가 지나면 새 요청으로 바꾼다 (마이크는 그대로)
    /// - Returns: 시작하지 못했거나 계속 실패해서 그만뒀으면 false
    @discardableResult
    func listenContinuously(
        for allowed: Set<VoiceHelpCommand>,
        language: VoiceHelpLanguage,
        silence: Duration = .milliseconds(800),
        onCommand: @MainActor (VoiceHelpCommand) -> Void
    ) async -> Bool {
        stop() // 이전 듣기가 남아 있으면 정리
        guard !Task.isCancelled else { return true }
        guard supportsContinuousListening(in: language), let recognizer = speechRecognizer(for: language) else {
            VoiceHelpLog.debug("계속 듣기: \(language.localeIdentifier) 온디바이스 인식을 쓸 수 없음")
            return false
        }

        let id = UUID()
        listeningID = id
        do {
            try startAudio()
        } catch {
            VoiceHelpLog.debug("계속 듣기: 마이크 시작 실패 \(error)")
            stopAudio()
            return false
        }
        VoiceHelpLog.debug("계속 듣기 시작 \(allowed) / \(language.localeIdentifier)")

        // 바로 오류로 끝나는 일이 연달아 생기면(인식기 문제) 무한 반복하지 않고 그만둔다
        var quickFailures = 0
        var succeeded = true
        while !Task.isCancelled, listeningID == id {
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.contextualStrings = allowed.flatMap { $0.spokenPhrases(in: language) }
            request.taskHint = .confirmation
            request.requiresOnDeviceRecognition = true

            let session = UtteranceSession(silence: silence)
            utterance = session
            feeder.setRequest(request)
            let startedAt = ContinuousClock.now
            let text = await session.run(recognizer: recognizer, request: request, maxDuration: .seconds(50))
            request.endAudio()
            if utterance === session { utterance = nil }
            guard !Task.isCancelled, listeningID == id else { break }
            feeder.setRequest(nil)

            if let text {
                quickFailures = 0
                VoiceHelpLog.debug("계속 듣기: 들린 덩어리 \"\(text)\"")
                if let command = VoiceHelpCommand.matchStandalone(text, allowed: allowed, language: language) {
                    VoiceHelpLog.debug("계속 듣기: 명령 \(command)")
                    onCommand(command)
                }
            } else if let error = session.errorDescription {
                // 한참 조용해서 끝난 경우("No speech detected")는 정상. 시작하자마자 실패한 경우만 센다
                if ContinuousClock.now - startedAt < .seconds(2) {
                    quickFailures += 1
                    VoiceHelpLog.debug("계속 듣기: 바로 실패 \(quickFailures)번째 - \(error)")
                    if quickFailures >= 5 {
                        succeeded = false
                        break
                    }
                    try? await Task.sleep(for: .seconds(1))
                } else {
                    quickFailures = 0
                }
            }
        }

        // 이미 다른 듣기가 마이크를 쓰고 있으면(stop() 후 새로 시작) 건드리지 않는다
        if listeningID == id { stopAudio() }
        VoiceHelpLog.debug("계속 듣기 끝 (마이크 소리 \(bufferCounter.count)조각)")
        return succeeded
    }

    /// 계속 듣기의 인식 결과를 받는 클로저 (결과는 메인 스레드로 넘겨서 처리)
    nonisolated fileprivate static func makeUtteranceHandler(
        session: UtteranceSession
    ) -> (SFSpeechRecognitionResult?, Error?) -> Void {
        { result, error in
            let transcript = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let errorDescription = error.map { error in
                let nsError = error as NSError
                return "\(nsError.domain) \(nsError.code) \(nsError.localizedDescription)"
            }
            Task { @MainActor in
                session.receive(transcript: transcript, isFinal: isFinal, errorDescription: errorDescription)
            }
        }
    }
}

/// 계속 듣기에서 말 한 덩어리를 받는 동안의 상태
/// - 글자가 silence 동안 안 바뀜 / 인식 끝 / 오류 / 최대 시간 / 취소 중 먼저 오는 하나로 딱 한 번만 결과를 돌려준다
@MainActor
fileprivate final class UtteranceSession {
    private let silence: Duration
    private var task: SFSpeechRecognitionTask?
    /// 지금까지 들린 글자 (덩어리가 끝나면 이게 결과)
    private var latestTranscript: String?
    /// 인식 오류 (없으면 nil)
    private(set) var errorDescription: String?
    private var continuation: CheckedContinuation<String?, Never>?
    private var finished = false
    /// "조용해진 지 silence만큼 지났나" 타이머. 글자가 바뀔 때마다 처음부터 다시 잰다
    private var silenceTimer: Task<Void, Never>?

    init(silence: Duration) {
        self.silence = silence
    }

    /// 한 덩어리가 끝날 때까지 기다렸다가 들린 글자를 돌려준다 (아무 말도 없었으면 nil)
    func run(recognizer: SFSpeechRecognizer, request: SFSpeechAudioBufferRecognitionRequest, maxDuration: Duration) async -> String? {
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                guard !finished else {
                    continuation.resume(returning: nil)
                    return
                }
                self.continuation = continuation
                task = recognizer.recognitionTask(
                    with: request,
                    resultHandler: VoiceCommandListener.makeUtteranceHandler(session: self)
                )
                Task { @MainActor [weak self] in
                    try? await Task.sleep(for: maxDuration)
                    self?.finish()
                }
            }
        } onCancel: {
            Task { @MainActor in self.finish(discarding: true) }
        }
    }

    func receive(transcript: String?, isFinal: Bool, errorDescription: String?) {
        guard !finished else { return }
        if let errorDescription {
            self.errorDescription = errorDescription
        }
        if let transcript, transcript != latestTranscript {
            latestTranscript = transcript
            restartSilenceTimer()
        }
        if isFinal || errorDescription != nil {
            finish()
        }
    }

    private func restartSilenceTimer() {
        silenceTimer?.cancel()
        let silence = silence
        silenceTimer = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: silence)
            } catch {
                return // 글자가 또 바뀌어서 타이머를 새로 시작함
            }
            self?.finish()
        }
    }

    /// - discarding: true면 들린 글자를 버린다 (멈춤·취소)
    func finish(discarding: Bool = false) {
        guard !finished else { return }
        finished = true
        silenceTimer?.cancel()
        silenceTimer = nil
        task?.cancel()
        task = nil
        continuation?.resume(returning: discarding ? nil : latestTranscript)
        continuation = nil
    }
}

// MARK: - 마이크 소리 → 인식 요청

/// 오디오 스레드에서 받은 마이크 소리를 지금의 인식 요청에 넘긴다
/// - 요청은 메인 스레드에서 바꾸고, 소리는 오디오 스레드에서 넣기 때문에 잠금(lock)으로 보호한다
nonisolated final class RecognitionRequestFeeder: @unchecked Sendable {
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?

    func setRequest(_ request: SFSpeechAudioBufferRecognitionRequest?) {
        lock.lock(); defer { lock.unlock() }
        self.request = request
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.lock(); defer { lock.unlock() }
        request?.append(buffer)
    }
}

// MARK: - 한 번의 듣기

/// 한 번 듣는 동안의 상태
/// - 명령 인식 / 제한 시간 / 취소 / 인식 종료 중 먼저 오는 것 하나로 딱 한 번만 결과를 돌려준다
///   (continuation을 두 번 resume하면 앱이 죽기 때문에 finished로 막는다)
@MainActor
private final class ListeningSession {
    let allowed: Set<VoiceHelpCommand>
    let language: VoiceHelpLanguage
    var task: SFSpeechRecognitionTask?
    /// 마이크 소리 조각 수 (디버그)
    var bufferCounter: BufferCounter { counter }
    private let counter: BufferCounter
    /// 글자를 한 번이라도 받았는지
    private(set) var receivedTranscript = false
    /// 인식 오류 (없으면 nil)
    private(set) var errorDescription: String?
    private var continuation: CheckedContinuation<VoiceCommandListener.ListenResult, Never>?
    private var finished = false

    init(allowed: Set<VoiceHelpCommand>, language: VoiceHelpLanguage, counter: BufferCounter) {
        self.allowed = allowed
        self.language = language
        self.counter = counter
    }

    func start(continuation: CheckedContinuation<VoiceCommandListener.ListenResult, Never>) {
        guard !finished else {
            continuation.resume(returning: .noCommand)
            return
        }
        self.continuation = continuation
    }

    /// 음성 인식이 글자를 줄 때마다 불린다
    // 명령 인식 / 제한 시간 / 취소 / 인식 종료 중 먼저 오는 하나로 딱 한 번만 결과를 리턴
    func receive(transcript: String?, isFinal: Bool, errorDescription: String?) {
        if let transcript {
            receivedTranscript = true
            VoiceHelpLog.debug("들린 말: \"\(transcript)\"\(isFinal ? " (끝)" : "")")
        }
        if let errorDescription {
            self.errorDescription = errorDescription
            VoiceHelpLog.debug("인식 오류: \(errorDescription)")
        }
        if let transcript, let command = VoiceHelpCommand.match(transcript, allowed: allowed, language: language) {
            finish(.command(command))
        } else if isFinal || errorDescription != nil {
            // 말이 끝났는데 명령이 아니었거나 인식이 끊김 → 못 알아들음
            finish(.noCommand)
        }
    }

    func finish(_ result: VoiceCommandListener.ListenResult) {
        guard !finished else { return }
        finished = true
        task?.cancel()
        task = nil
        continuation?.resume(returning: result)
        continuation = nil
    }
}

// MARK: - 마이크 소리 조각 세기 (디버그)

/// 오디오 스레드에서 늘리고 메인 스레드에서 읽기 때문에 잠금(lock)으로 보호한다
nonisolated final class BufferCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0

    var count: Int {
        lock.lock(); defer { lock.unlock() }
        return value
    }

    func increment() {
        lock.lock(); defer { lock.unlock() }
        value += 1
    }
}
