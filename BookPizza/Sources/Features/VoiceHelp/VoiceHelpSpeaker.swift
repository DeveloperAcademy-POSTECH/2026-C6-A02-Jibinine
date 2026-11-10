//
//  VoiceHelpSpeaker.swift
//  BookPizza
//
//  Created by kosoobin on 11/9/26.
//

import AVFoundation
import UIKit

/// 음성 도움말의 "말하기" 담당
/// - VoiceOver가 켜져 있으면 VoiceOver 목소리로 읽는다 (사용자가 설정한 목소리·속도 그대로)
/// - VoiceOver가 꺼져 있으면(시뮬레이터·개발 중 확인용) 시스템 음성 합성으로 읽는다
/// - speak()는 다 읽을 때까지 기다렸다가 돌아온다 → 다 읽은 뒤에 신호음 → 듣기 순서를 지킬 수 있다
/// - language: 문장의 언어를 알려줘서 그 언어 목소리로 읽게 한다 (영어 대본은 영어 목소리)
@MainActor
final class VoiceHelpSpeaker: NSObject {
    /// VoiceOver가 꺼져 있을 때 쓰는 음성 합성기
    private let synthesizer = AVSpeechSynthesizer()
    /// 음성 합성기가 다 읽었을 때 이어서 실행할 continuation (한 번에 한 문장만 읽는다)
    private var synthesizerContinuation: CheckedContinuation<Void, Never>?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    // MARK: - 말하기

    /// 문장을 읽고, 다 읽을 때까지 기다린다
    /// - 부른 Task가 취소되면(화면을 떠남 등) 바로 돌아온다
    /// - VoiceOver가 화면 이동·다른 요소를 읽느라 안내가 중간에 끊기면, 잠깐 쉬었다가 처음부터 다시 읽는다 (최대 3번)
    ///   (앱을 막 켰을 때 VoiceOver가 탭 바·툴바를 읽으면서 첫 안내를 덮어버리는 문제)
    /// - queued: true면 VoiceOver가 지금 읽고 있는 말을 끊지 않고, 다 읽은 뒤에 이어서 읽는다
    ///   (자동으로 시작하는 안내용. 화면 요소·본문 읽기와 겹치지 않게)
    func speak(_ text: String, language: VoiceHelpLanguage, queued: Bool = false) async {
        guard !Task.isCancelled else { return }
        guard UIAccessibility.isVoiceOverRunning else {
            await speakWithSynthesizer(text, language: language)
            return
        }
        for attempt in 0..<Self.maximumAnnouncementAttempts {
            guard !Task.isCancelled else { return }
            if attempt > 0 {
                try? await Task.sleep(for: .seconds(1)) // VoiceOver가 하던 말을 마칠 시간을 준다
            }
            let finished = await announceWithVoiceOver(text, language: language, queued: queued)
            VoiceHelpLog.debug("안내 \(attempt + 1)번째: \(finished ? "끝까지 읽음" : "끊김") - \(text.prefix(20))…")
            if finished { return }
        }
    }

    private static let maximumAnnouncementAttempts = 3

    /// VoiceOver가 화면을 훑는 동안(초점이 계속 옮겨 다니는 동안) 기다린다
    /// - 화면에 막 들어오면 VoiceOver가 상태 막대·탭 바·첫 요소 등을 차례로 읽는다. 그사이에 안내를 시작하면 묻힌다
    /// - 초점 이동이 quiet 동안 없으면 "조용해졌다"고 보고 끝. 계속 바뀌면 maximum에서 끝
    func waitForVoiceOverToSettle(
        quiet: Duration = .milliseconds(1500),
        maximum: Duration = .seconds(10)
    ) async {
        guard UIAccessibility.isVoiceOverRunning else { return }
        let start = ContinuousClock.now
        let tracker = FocusChangeTracker()
        defer { tracker.invalidate() }
        while !Task.isCancelled {
            let now = ContinuousClock.now
            if now - tracker.lastChange >= quiet || now - start >= maximum { break }
            try? await Task.sleep(for: .milliseconds(250))
        }
        VoiceHelpLog.debug("VoiceOver 조용해질 때까지 기다림: \(ContinuousClock.now - start)")
    }

    /// 읽고 있는 말을 멈춘다 (음성 합성만 멈출 수 있다. VoiceOver 안내는 시스템이 관리)
    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        resumeSynthesizer()
    }

    // MARK: - 신호음

    /// 신호음 재생기 (한 번 만들어 두고 다시 쓴다)
    private var tonePlayer: AVAudioPlayer?

    /// "이제 말해 주세요" 신호음을 울리고, 소리가 끝날 때까지 기다린다
    /// - 시스템 효과음(AudioServicesPlaySystemSound)은 무음 모드·시스템 음량 설정에 따라 안 들릴 수 있어서,
    ///   짧은 "띠링" 소리를 코드로 만들어 앱 오디오로 직접 재생한다
    /// - 오디오 세션을 playAndRecord로 켜 둔다: 무음 모드에서도 들리고, 바로 이어지는 듣기(마이크)와 같은 설정이라 전환이 매끄럽다
    /// - 소리가 끝난 뒤 조금 더 쉬어서, 마이크가 신호음 자체를 듣지 않게 한다
    func playListeningTone() async {
        guard !Task.isCancelled else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: .defaultToSpeaker)
            try session.setActive(true)

            let player = try tonePlayer ?? AVAudioPlayer(data: Self.listeningToneData)
            tonePlayer = player
            player.volume = 1
            player.currentTime = 0
            player.play()
            VoiceHelpLog.debug("신호음 재생")
            try? await Task.sleep(for: .seconds(player.duration))
        } catch {
            VoiceHelpLog.debug("신호음 재생 실패: \(error)")
        }
        try? await Task.sleep(for: .milliseconds(250))
    }

    /// 신호음 소리 데이터 (WAV): 880Hz → 1320Hz 두 음, 각각 앞뒤를 부드럽게 줄여 "딱" 소리가 나지 않게
    private static let listeningToneData: Data = makeToneWAV(
        notes: [(frequency: 880, duration: 0.12), (frequency: 1320, duration: 0.16)]
    )

    /// 사인파로 짧은 소리를 만들어 WAV 파일 형식(Data)으로 돌려준다 (16비트 모노 44.1kHz)
    nonisolated private static func makeToneWAV(notes: [(frequency: Double, duration: Double)]) -> Data {
        let sampleRate = 44_100.0
        var samples: [Int16] = []
        for note in notes {
            let count = Int(sampleRate * note.duration)
            let fade = Int(sampleRate * 0.01) // 10ms 동안 커지고 작아지기
            for index in 0..<count {
                let envelope = min(1, Double(min(index, count - index)) / Double(fade))
                let value = sin(2 * .pi * note.frequency * Double(index) / sampleRate) * envelope * 0.6
                samples.append(Int16(value * Double(Int16.max)))
            }
        }

        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        let byteCount = samples.count * 2
        data.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36 + byteCount))
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8)); append(UInt32(16))
        append(UInt16(1)); append(UInt16(1))                      // PCM, 모노
        append(UInt32(44_100)); append(UInt32(44_100 * 2))        // 샘플레이트, 초당 바이트
        append(UInt16(2)); append(UInt16(16))                      // 블록 크기, 비트 수
        data.append(contentsOf: Array("data".utf8)); append(UInt32(byteCount))
        for sample in samples { append(sample) }
        return data
    }

    // MARK: - VoiceOver 안내

    /// VoiceOver로 문장을 읽고, VoiceOver가 다 읽었다고 알려줄 때까지 기다린다
    /// - 우선순위 high: 사용자가 화면을 만져도 중간에 끊기지 않게
    /// - 언어 속성(.accessibilitySpeechLanguage): VoiceOver 목소리 언어와 문장 언어가 달라도 문장 언어의 목소리로 읽는다
    /// - 끝났다는 알림(announcementDidFinishNotification)이 오지 않는 경우를 대비해 넉넉한 제한 시간을 둔다
    /// - Returns: 끝까지 읽었으면 true, 다른 말에 끊겼으면 false (제한 시간·취소는 다시 읽지 않도록 true)
    private func announceWithVoiceOver(_ text: String, language: VoiceHelpLanguage, queued: Bool) async -> Bool {
        let waiter = AnnouncementWaiter(text: text)
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                waiter.start(continuation: continuation)

                // Swift AttributedString에는 언어 속성이 없어서, UIKit 방식(NSAttributedString + 속성 키)으로 보낸다
                let announcement = NSAttributedString(string: text, attributes: [
                    .accessibilitySpeechAnnouncementPriority: UIAccessibilityPriority.high,
                    .accessibilitySpeechLanguage: language.localeIdentifier,
                    // true: 지금 읽는 말을 끊지 않고 뒤에 줄 선다
                    .accessibilitySpeechQueueAnnouncement: NSNumber(value: queued)
                ])
                UIAccessibility.post(notification: .announcement, argument: announcement)

                // 줄 서는 안내는 앞의 말(본문 한 문단 등)이 끝날 때까지 기다릴 수 있어서 넉넉하게
                let timeout = Self.estimatedDuration(of: text, language: language) + (queued ? .seconds(30) : .zero)
                Task { @MainActor in
                    try? await Task.sleep(for: timeout)
                    waiter.finish()
                }
            }
        } onCancel: {
            Task { @MainActor in waiter.finish() }
        }
    }

    /// 다 읽었다는 알림이 안 올 때 기다릴 최대 시간 (넉넉하게 잡고 + 2초)
    /// - 한글은 한 글자가 한 음절이라 글자당 0.25초, 영어는 한 글자가 훨씬 짧게 읽혀서 글자당 0.1초
    private static func estimatedDuration(of text: String, language: VoiceHelpLanguage) -> Duration {
        let perCharacter: Double = switch language {
        case .korean: 250
        case .english: 100
        }
        return .milliseconds(Int(Double(text.count) * perCharacter) + 2_000)
    }

    // MARK: - 음성 합성 (VoiceOver 꺼짐)

    private func speakWithSynthesizer(_ text: String, language: VoiceHelpLanguage) async {
        stop() // 앞 문장이 남아 있으면 정리
        await withTaskCancellationHandler {
            // 콜백을 async로 바꾸기
            await withCheckedContinuation { continuation in
                synthesizerContinuation = continuation
                let utterance = AVSpeechUtterance(string: text)
                utterance.voice = AVSpeechSynthesisVoice(language: language.localeIdentifier)
                synthesizer.speak(utterance)
            }
        } onCancel: {
            Task { @MainActor in self.stop() }
        }
    }

    private func resumeSynthesizer() {
        synthesizerContinuation?.resume()
        synthesizerContinuation = nil
    }
}

// MARK: - AVSpeechSynthesizerDelegate

extension VoiceHelpSpeaker: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.resumeSynthesizer() }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.resumeSynthesizer() }
    }
}

// MARK: - VoiceOver 안내 끝 기다리기

/// VoiceOver 안내 하나가 끝나기를 기다리는 도우미
/// - 끝남 알림 / 제한 시간 / 취소 중 먼저 오는 것 하나로 딱 한 번만 이어서 실행한다
///   (continuation을 두 번 resume하면 앱이 죽기 때문에 finished로 막는다)
@MainActor
private final class AnnouncementWaiter {
    private let text: String
    private var continuation: CheckedContinuation<Bool, Never>?
    private var observer: NSObjectProtocol?
    private var finished = false

    init(text: String) {
        self.text = text
    }

    func start(continuation: CheckedContinuation<Bool, Never>) {
        guard !finished else {
            continuation.resume(returning: true)
            return
        }
        self.continuation = continuation
        observer = NotificationCenter.default.addObserver(
            forName: UIAccessibility.announcementDidFinishNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            // 다른 화면이 보낸 안내가 끝난 알림은 무시하고, 내가 보낸 문장이 끝났을 때만 이어간다
            let finishedText = notification.userInfo?[UIAccessibility.announcementStringValueUserInfoKey] as? String
            // 끝까지 읽었는지(true) 다른 말에 끊겼는지(false). 값이 없으면 끝까지 읽은 것으로 본다
            let wasSuccessful = (notification.userInfo?[UIAccessibility.announcementWasSuccessfulUserInfoKey] as? NSNumber)?.boolValue ?? true
            MainActor.assumeIsolated {
                guard let self, finishedText == self.text else { return }
                self.finish(successful: wasSuccessful)
            }
        }
    }

    /// - successful: false면 "끊겨서 다시 읽어야 함". 제한 시간·취소로 끝낼 때는 기본값 true (계속 반복하지 않게)
    func finish(successful: Bool = true) {
        guard !finished else { return }
        finished = true
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
        observer = nil
        continuation?.resume(returning: successful)
        continuation = nil
    }
}

// MARK: - VoiceOver 초점 이동 감지

/// VoiceOver 초점이 마지막으로 옮겨 간 시각을 기록한다 (waitForVoiceOverToSettle에서 사용)
@MainActor
private final class FocusChangeTracker {
    private(set) var lastChange = ContinuousClock.now
    private var observer: NSObjectProtocol?

    init() {
        observer = NotificationCenter.default.addObserver(
            forName: UIAccessibility.elementFocusedNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.lastChange = .now
            }
        }
    }

    func invalidate() {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
        observer = nil
    }
}
