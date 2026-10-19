import SwiftUI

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
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle("음성 메모")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { recorder.cancel(); onCancel() }.disabled(isSaving)
                }
            }
        }
        .presentationDetents([.height(260)])
        .interactiveDismissDisabled(recorder.isRecording || isSaving)
        .onChange(of: recorder.recordedURL) { _, url in
            if url != nil { saveRecording() }
        }
        .onDisappear { if !isSaving { recorder.cancel() } }
    }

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

nonisolated enum AnnotationTime {
    static func label(_ duration: TimeInterval) -> String {
        guard duration.isFinite, duration >= 0, duration < Double(Int.max) else { return "0:00" }
        let seconds = Int(duration)
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
