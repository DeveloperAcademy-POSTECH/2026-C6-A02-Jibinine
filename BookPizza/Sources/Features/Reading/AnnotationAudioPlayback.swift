import AVFAudio
import Combine
import Foundation

/// 내려받은 로컬 음성 파일을 재생한다. 다운로드·서버 저장은 이 객체가 아닌 서비스가 담당한다.
@MainActor
final class AnnotationAudioPlayback: NSObject, AVAudioPlayerDelegate {
    private var player: AVAudioPlayer?
    private var interruption: AnyCancellable?
    private var ownsAudioSession = false
    var onFinish: (() -> Void)?

    /// 기존 재생을 먼저 정지해 음성 메모가 여러 개 동시에 재생되지 않게 한다.
    func play(url: URL) throws {
        stop()
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .spokenAudio)
        try session.setActive(true)
        ownsAudioSession = true
        interruption = NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)
            .receive(on: DispatchQueue.main).sink { [weak self] notification in
                guard let value = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                      value == AVAudioSession.InterruptionType.began.rawValue else { return }
                Task { @MainActor in self?.finish() }
            }
        #endif
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            self.player = player
            player.delegate = self
            guard player.play() else { throw AnnotationError.invalidData }
        } catch {
            stop()
            throw error
        }
    }

    func stop() {
        guard player != nil || ownsAudioSession else { return }
        player?.stop()
        player = nil
        interruption = nil
        #if os(iOS)
        if ownsAudioSession {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        #endif
        ownsAudioSession = false
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let id = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            guard let self, self.player.map(ObjectIdentifier.init) == id else { return }
            self.finish()
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        let id = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            guard let self, self.player.map(ObjectIdentifier.init) == id else { return }
            self.finish()
        }
    }

    private func finish() {
        stop()
        onFinish?()
    }
}
