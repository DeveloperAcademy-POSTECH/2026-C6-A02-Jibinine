import SwiftUI

/// 녹음 시작·정지·저장을 연결하는 시트. 실제 마이크 제어는 AudioMemoRecorder가 담당한다.
struct AudioMemoRecordingView: View {
    let color: Color
    let onSave: @MainActor (AnnotationMediaFile) async -> Bool
    let onCancel: () -> Void
    @StateObject private var recorder = AudioMemoRecorder()
    @State private var isSaving = false
    @State private var saveFailed = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text(AnnotationTime.label(recorder.duration))
                    .font(.title.monospacedDigit())
                if isSaving || recorder.isRequestingPermission {
                    ProgressView()
                } else if recorder.isRecording {
                    Button {
                        recorder.stop()
                    } label: {
                        Label("정지", systemImage: "stop.fill")
                    }
                    .tint(.red)
                } else if saveFailed {
                    Button("다시 저장") { saveRecording() }
                } else {
                    Button {
                        Task { await recorder.start() }
                    } label: {
                        Label("녹음 시작", systemImage: "mic.fill")
                    }
                }
                if let message = recorder.errorMessage {
                    Text(message).font(.caption).foregroundStyle(.red)
                }
                if saveFailed { Text("녹음을 저장하지 못했어요.").font(.caption).foregroundStyle(.red) }
            }
            .buttonStyle(.borderedProminent)
            .tint(color)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle("음성 메모")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { recorder.cancel(); onCancel() }.disabled(isSaving)
                }
            }
        }
        .frame(idealWidth: 320, maxWidth: 360, idealHeight: 320)
        .presentationSizing(.fitted)
        .presentationDetents([.height(320)])
        .interactiveDismissDisabled(recorder.isRecording || isSaving)
        // 정지 후 녹음 파일이 확정되면 별도의 완료 버튼 없이 저장을 요청한다.
        .onChange(of: recorder.recordedURL) { _, url in
            if url != nil { saveRecording() }
        }
        .onDisappear { if !isSaving { recorder.cancel() } }
    }

    /// 저장에 성공한 뒤에만 임시 녹음 파일을 지운다. 실패 시에는 재시도를 위해 남겨 둔다.
    private func saveRecording() {
        guard !isSaving, let url = recorder.recordedURL else { return }
        let file = AnnotationMediaFile(url: url, kind: .audio, duration: recorder.duration)
        isSaving = true
        saveFailed = false
        Task {
            let saved = await onSave(file)
            isSaving = false
            saveFailed = !saved
            if saved { recorder.cancel() }
        }
    }
}

/// 녹음·재생 시간을 '분:초'로 표시하는 공통 변환 함수.
nonisolated enum AnnotationTime {
    static func label(_ duration: TimeInterval, padsMinutes: Bool = false) -> String {
        guard duration.isFinite, duration >= 0, duration < Double(Int.max) else {
            return padsMinutes ? "00:00" : "0:00"
        }
        let seconds = Int(duration)
        return String(format: padsMinutes ? "%02d:%02d" : "%d:%02d", seconds / 60, seconds % 60)
    }
}

#if DEBUG
#Preview("음성 메모 · 녹음 시작") {
    AudioMemoRecordingView(
        color: Color(ParticipantColor.color1.annotationUIColor),
        onSave: { _ in true },
        onCancel: {}
    )
    .frame(width: 320, height: 320)
    .preferredColorScheme(.light)
}

#Preview("음성 메모 · 팝업 표시") {
    @Previewable @State var isPresented = true

    Color.surfaceCanvas
        .overlay {
            Button("음성 메모 열기") { isPresented = true }
        }
        .sheet(isPresented: $isPresented) {
            AudioMemoRecordingView(
                color: Color(ParticipantColor.color1.annotationUIColor),
                onSave: { _ in isPresented = false; return true },
                onCancel: { isPresented = false }
            )
        }
        .preferredColorScheme(.light)
}
#endif
