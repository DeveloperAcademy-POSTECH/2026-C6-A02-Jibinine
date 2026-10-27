import SwiftUI

/// 신고 사유만 입력받는다. 접수 성공은 Firestore 저장이 끝난 뒤 안내한다.
struct ReadingDiscussionReportView: View {
    @ObservedObject var model: ReadingDiscussionsViewModel
    let target: DiscussionReport.Target
    @Environment(\.dismiss) private var dismiss
    @State private var reason = ""
    @State private var showsResult = false
    @State private var didSubmit = false
    @State private var resultMessage = ""

    private var trimmedReason: String { reason.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("신고 사유를 입력해 주세요 (1000자 이내)", text: $reason, axis: .vertical)
                        .lineLimit(5...10)
                        .analyticsMask()
                } header: {
                    Text(target.kind == .discussion ? "글 신고 사유" : "댓글 신고 사유")
                }
            }
            .disabled(model.isSubmittingReport || didSubmit)
            .navigationTitle("신고하기")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { dismiss() }
                        .disabled(model.isSubmittingReport || didSubmit)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task {
                            do {
                                try await model.submitReport(reason: trimmedReason, target: target)
                                didSubmit = true
                                resultMessage = "접수한 내용은 운영자가 확인해요."
                            } catch {
                                resultMessage = error.localizedDescription
                            }
                            showsResult = true
                        }
                    } label: {
                        if model.isSubmittingReport { ProgressView() }
                        else { Text("신고") }
                    }
                    .disabled(trimmedReason.isEmpty || trimmedReason.count > 1000
                              || model.isSubmittingReport || didSubmit)
                    .accessibilityLabel("신고 접수")
                }
            }
            .alert(didSubmit ? "신고가 접수됐어요" : "신고를 접수하지 못했어요", isPresented: $showsResult) {
                Button("확인") { if didSubmit { dismiss() } }
            } message: {
                Text(resultMessage)
            }
        }
        .interactiveDismissDisabled(model.isSubmittingReport || didSubmit)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
