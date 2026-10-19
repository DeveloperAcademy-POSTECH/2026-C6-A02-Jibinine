import AVFAudio
import Combine
import UIKit

@MainActor
final class AudioMemoRecorder: NSObject, ObservableObject, AVAudioRecorderDelegate {
    @Published private(set) var isRequestingPermission = false
    @Published private(set) var isRecording = false
    @Published private(set) var duration: TimeInterval = 0
    @Published private(set) var recordedURL: URL?
    @Published private(set) var errorMessage: String?
    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var notifications: Set<AnyCancellable> = []
    private var requestID = UUID()
    private var ownsAudioSession = false

    override init() {
        super.init()
        NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)
            .receive(on: DispatchQueue.main).sink { [weak self] notification in
                guard let value = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                      value == AVAudioSession.InterruptionType.began.rawValue else { return }
                Task { @MainActor in self?.stop() }
            }.store(in: &notifications)
        NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)
            .receive(on: DispatchQueue.main).sink { [weak self] _ in
                Task { @MainActor in self?.stop() }
            }.store(in: &notifications)
    }

    func start() async {
        guard !isRecording, !isRequestingPermission else { return }
        cancel()
        errorMessage = nil
        guard Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") != nil else {
            errorMessage = "마이크 권한 설정을 확인해 주세요."
            return
        }
        let id = UUID()
        requestID = id
        isRequestingPermission = true
        let granted = await AVAudioApplication.requestRecordPermission()
        guard requestID == id else { return }
        isRequestingPermission = false
        guard granted else { errorMessage = "마이크 권한을 허용해 주세요."; return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: .defaultToSpeaker)
            try session.setActive(true)
            ownsAudioSession = true
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("reading-\(UUID().uuidString).m4a")
            let recorder = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44100,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 64000
            ])
            self.recorder = recorder
            recorder.delegate = self
            guard recorder.record() else { throw AnnotationError.invalidData }
            duration = 0
            isRecording = true
            timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.isRecording else { return }
                    self.duration = self.recorder?.currentTime ?? self.duration
                }
            }
        } catch {
            cancel()
            errorMessage = "녹음을 시작하지 못했어요."
        }
    }

    func stop() {
        guard isRecording, let recorder else { return }
        duration = max(duration, recorder.currentTime)
        isRecording = false
        timer?.invalidate()
        timer = nil
        recorder.stop()
        releaseAudioSession()
        guard duration > 0 else { errorMessage = "녹음된 내용이 없어요."; return }
        recordedURL = recorder.url
    }

    func cancel() {
        requestID = UUID()
        isRequestingPermission = false
        isRecording = false
        timer?.invalidate()
        timer = nil
        recorder?.stop()
        if let url = recorder?.url { AnnotationMediaFile(url: url, kind: .audio).removeTemporaryFile() }
        recorder = nil
        recordedURL = nil
        releaseAudioSession()
    }

    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        guard !flag else { return }
        let id = ObjectIdentifier(recorder)
        Task { @MainActor [weak self] in
            guard let self, self.recorder.map(ObjectIdentifier.init) == id else { return }
            self.cancel()
            self.errorMessage = "녹음이 중단됐어요."
        }
    }

    private func releaseAudioSession() {
        guard ownsAudioSession else { return }
        ownsAudioSession = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
