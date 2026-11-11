import AVFAudio
import Combine
import UIKit

/// 마이크 권한과 녹음 상태를 관리하고, 업로드 전의 임시 m4a 파일을 만든다.
@MainActor
final class AudioMemoRecorder: NSObject, ObservableObject, AVAudioRecorderDelegate {
    @Published private(set) var isRequestingPermission = false
    @Published private(set) var isRecording = false
    @Published private(set) var duration: TimeInterval = 0
    @Published private(set) var recordedURL: URL?
    @Published private(set) var errorResource: LocalizedStringResource?
    var errorMessage: String? {
        errorResource.map { VoiceOverLocalization(isVoiceOverEnabled: false)($0) }
    }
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

    /// 사용자가 시작을 누를 때만 권한을 요청한다. 취소 후 늦게 도착한 허용 응답은 무시한다.
    func start() async {
        guard !isRecording, !isRequestingPermission else { return }
        cancel()
        errorResource = nil
        guard Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") != nil else {
            errorResource = LocalizedStringResource("reading.recording.error.permissionSetup", defaultValue: "마이크 권한 설정을 확인해 주세요.", table: "VoiceOver")
            return
        }
        let id = UUID()
        requestID = id
        isRequestingPermission = true
        let granted = await AVAudioApplication.requestRecordPermission()
        guard requestID == id else { return }
        isRequestingPermission = false
        guard granted else {
            errorResource = LocalizedStringResource("reading.recording.error.permissionRequired", defaultValue: "마이크 권한을 허용해 주세요.", table: "VoiceOver")
            return
        }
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
            errorResource = LocalizedStringResource("reading.recording.error.startFailed", defaultValue: "녹음을 시작하지 못했어요.", table: "VoiceOver")
        }
    }

    /// 녹음을 끝내고 recordedURL을 공개한다. 파일 삭제나 Firebase 업로드는 여기서 하지 않는다.
    func stop() {
        guard isRecording, let recorder else { return }
        duration = max(duration, recorder.currentTime)
        isRecording = false
        timer?.invalidate()
        timer = nil
        recorder.stop()
        releaseAudioSession()
        guard duration > 0 else {
            errorResource = LocalizedStringResource("reading.recording.error.empty", defaultValue: "녹음된 내용이 없어요.", table: "VoiceOver")
            return
        }
        recordedURL = recorder.url
    }

    /// 권한 대기·녹음·타이머를 중단하고, 이 녹음기가 만든 임시 파일을 정리한다.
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
            self.errorResource = LocalizedStringResource("reading.recording.error.interrupted", defaultValue: "녹음이 중단됐어요.", table: "VoiceOver")
        }
    }

    private func releaseAudioSession() {
        guard ownsAudioSession else { return }
        ownsAudioSession = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
