//
//  VoiceCommandListener.swift
//  BookPizza
//
//  Created by kosoobin on 11/9/26.
//

import AVFoundation
import Speech

/// 음성 도움말의 "듣기" 담당
/// - 마이크로 들은 말을 음성 인식(Speech)으로 글자로 바꾸고, "도움말 / 더 듣기 / 그만"이 들리면 바로 돌려준다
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

    /// 한국어 음성 인식기 (기기·설정에 따라 nil일 수 있음)
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ko-KR"))
    private let audioEngine = AVAudioEngine()
    /// 지금 듣고 있는 한 번의 듣기
    private var session: ListeningSession?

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
    func listen(for allowed: Set<VoiceHelpCommand>, timeout: Duration = .seconds(7)) async -> ListenResult {
        stop() // 이전 듣기가 남아 있으면 정리
        guard !Task.isCancelled else { return .noCommand }
        guard let recognizer, recognizer.isAvailable else { return .unavailable }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true // 말하는 도중에도 결과를 받아 "도움말"이 들리는 즉시 반응
        // 지금 받을 명령의 표현을 미리 알려준다 → "도움말", "그만" 같은 짧은 말을 더 잘 알아듣는다
        request.contextualStrings = allowed.flatMap(\.spokenPhrases)
        // 긴 받아쓰기가 아니라 짧은 대답이라는 힌트
        request.taskHint = .confirmation
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true // 가능하면 음성을 서버로 보내지 않고 기기 안에서 인식
        }
        VoiceHelpLog.debug("듣기 시작 \(allowed) / 온디바이스: \(request.requiresOnDeviceRecognition)")

        do {
            try startAudio(feeding: request)
        } catch {
            stopAudio()
            return .unavailable
        }

        let session = ListeningSession(allowed: allowed)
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

        stop()
        VoiceHelpLog.debug("듣기 결과: \(result)")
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
    private func startAudio(feeding request: SFSpeechAudioBufferRecognitionRequest) throws {
        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.playAndRecord, mode: .default, options: .defaultToSpeaker)
        try audioSession.setActive(true, options: .notifyOthersOnDeactivation)

        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.makeTapBlock(request: request))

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
        request: SFSpeechAudioBufferRecognitionRequest
    ) -> AVAudioNodeTapBlock {
        { buffer, _ in request.append(buffer) }
    }

    /// 음성 인식 결과를 받는 클로저 (결과는 메인 스레드로 넘겨서 처리)
    nonisolated private static func makeResultHandler(
        session: ListeningSession
    ) -> (SFSpeechRecognitionResult?, Error?) -> Void {
        { result, error in
            let transcript = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let failed = error != nil
            Task { @MainActor in
                session.receive(transcript: transcript, isFinal: isFinal, failed: failed)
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
    var task: SFSpeechRecognitionTask?
    private var continuation: CheckedContinuation<VoiceCommandListener.ListenResult, Never>?
    private var finished = false

    init(allowed: Set<VoiceHelpCommand>) {
        self.allowed = allowed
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
    func receive(transcript: String?, isFinal: Bool, failed: Bool) {
        if let transcript { VoiceHelpLog.debug("들린 말: \"\(transcript)\"\(isFinal ? " (끝)" : "")") }
        if let transcript, let command = VoiceHelpCommand.match(transcript, allowed: allowed) {
            finish(.command(command))
        } else if isFinal || failed {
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
