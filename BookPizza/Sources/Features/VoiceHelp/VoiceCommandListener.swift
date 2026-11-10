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
/// - 한 번에 한 번만 듣는다: listen()을 부르면 명령을 알아듣거나, 제한 시간이 지나거나, 실패할 때까지 기다린다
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
    /// 지금 듣고 있는 한 번의 듣기
    private var session: ListeningSession?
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
            try startAudio(feeding: request)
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

    /// 듣기를 멈추고 마이크를 놓아준다
    func stop() {
        session?.finish(.noCommand)
        session = nil
        stopAudio()
    }

    // MARK: - 오디오

    /// 마이크 소리를 음성 인식 요청에 흘려보낸다
    /// - playAndRecord: 듣는 동안에도 VoiceOver·시스템 소리가 나올 수 있게 (음성 메모 녹음과 같은 설정)
    /// 이번 듣기에서 마이크 소리 조각을 몇 개 받았는지 (디버그: 마이크가 실제로 들어오는지 확인)
    private var bufferCounter = BufferCounter()

    private func startAudio(feeding request: SFSpeechAudioBufferRecognitionRequest) throws {
        bufferCounter = BufferCounter()
        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.playAndRecord, mode: .default, options: .defaultToSpeaker)
        try audioSession.setActive(true, options: .notifyOthersOnDeactivation)

        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.removeTap(onBus: 0)
        VoiceHelpLog.debug("마이크 형식: \(format.sampleRate)Hz, \(format.channelCount)채널")
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.makeTapBlock(request: request, counter: bufferCounter))

        audioEngine.prepare()
        try audioEngine.start()
    }

    private func stopAudio() {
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
        request: SFSpeechAudioBufferRecognitionRequest,
        counter: BufferCounter
    ) -> AVAudioNodeTapBlock {
        { buffer, _ in
            request.append(buffer)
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
