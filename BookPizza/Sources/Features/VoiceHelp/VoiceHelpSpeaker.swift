//
//  VoiceHelpSpeaker.swift
//  BookPizza
//
//  Created by kosoobin on 11/9/26.
//

import AVFoundation
import AudioToolbox
import UIKit

/// 음성 도움말의 "말하기" 담당
/// - VoiceOver가 켜져 있으면 VoiceOver 목소리로 읽는다 (사용자가 설정한 목소리·속도 그대로)
/// - VoiceOver가 꺼져 있으면(시뮬레이터·개발 중 확인용) 시스템 음성 합성으로 읽는다
/// - speak()는 다 읽을 때까지 기다렸다가 돌아온다 → 다 읽은 뒤에 신호음 → 듣기 순서를 지킬 수 있다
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
    func speak(_ text: String) async {
        guard !Task.isCancelled else { return }
        guard UIAccessibility.isVoiceOverRunning else {
            await speakWithSynthesizer(text)
            return
        }
        for attempt in 0..<Self.maximumAnnouncementAttempts {
            guard !Task.isCancelled else { return }
            if attempt > 0 {
                try? await Task.sleep(for: .seconds(1)) // VoiceOver가 하던 말을 마칠 시간을 준다
            }
            if await announceWithVoiceOver(text) { return }
        }
    }

    private static let maximumAnnouncementAttempts = 3

    /// 읽고 있는 말을 멈춘다 (음성 합성만 멈출 수 있다. VoiceOver 안내는 시스템이 관리)
    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        resumeSynthesizer()
    }

    // MARK: - 신호음

    /// "이제 말해 주세요" 신호음을 울리고, 소리가 끝날 때까지 기다린다
    /// - 1113: 시스템 녹음 시작음 (Siri·받아쓰기와 비슷한 소리라 익숙하다)
    /// - 소리가 끝난 뒤 조금 더 쉬어서, 마이크가 신호음 자체를 듣지 않게 한다
    func playListeningTone() async {
        guard !Task.isCancelled else { return }
        await withCheckedContinuation { continuation in
            AudioServicesPlaySystemSoundWithCompletion(Self.listeningToneID) {
                continuation.resume()
            }
        }
        try? await Task.sleep(for: .milliseconds(300))
    }

    private static let listeningToneID: SystemSoundID = 1113

    // MARK: - VoiceOver 안내

    /// VoiceOver로 문장을 읽고, VoiceOver가 다 읽었다고 알려줄 때까지 기다린다
    /// - 우선순위 high: 사용자가 화면을 만져도 중간에 끊기지 않게
    /// - 끝났다는 알림(announcementDidFinishNotification)이 오지 않는 경우를 대비해 넉넉한 제한 시간을 둔다
    /// - Returns: 끝까지 읽었으면 true, 다른 말에 끊겼으면 false (제한 시간·취소는 다시 읽지 않도록 true)
    private func announceWithVoiceOver(_ text: String) async -> Bool {
        let waiter = AnnouncementWaiter(text: text)
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                waiter.start(continuation: continuation)

                var announcement = AttributedString(text)
                announcement.accessibilitySpeechAnnouncementPriority = .high
                AccessibilityNotification.Announcement(announcement).post()

                let timeout = Self.estimatedDuration(of: text)
                Task { @MainActor in
                    try? await Task.sleep(for: timeout)
                    waiter.finish()
                }
            }
        } onCancel: {
            Task { @MainActor in waiter.finish() }
        }
    }

    /// 다 읽었다는 알림이 안 올 때 기다릴 최대 시간 (한글 기준 넉넉하게: 글자당 0.25초 + 2초)
    private static func estimatedDuration(of text: String) -> Duration {
        .milliseconds(Int(Double(text.count) * 250) + 2_000)
    }

    // MARK: - 음성 합성 (VoiceOver 꺼짐)

    private func speakWithSynthesizer(_ text: String) async {
        stop() // 앞 문장이 남아 있으면 정리
        await withTaskCancellationHandler {
            // 콜백을 async로 바꾸기
            await withCheckedContinuation { continuation in
                synthesizerContinuation = continuation
                let utterance = AVSpeechUtterance(string: text)
                utterance.voice = AVSpeechSynthesisVoice(language: "ko-KR")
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
