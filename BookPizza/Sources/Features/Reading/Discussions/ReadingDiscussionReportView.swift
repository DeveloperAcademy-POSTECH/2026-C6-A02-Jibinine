import SwiftUI

/// 신고 사유만 입력받는다. 접수 성공은 Firestore 저장이 끝난 뒤 안내한다.
struct ReadingDiscussionReportView: View {
    @ObservedObject var model: ReadingDiscussionsViewModel
    let target: DiscussionReport.Target
    @Environment(\.dismiss) private var dismiss
    @Environment(\.voiceOverLocalization) private var voiceOver
    @State private var reason = ""
    @State private var showsResult = false
    @State private var didSubmit = false
    @State private var resultMessage = ""

    private var trimmedReason: String { reason.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("", text: $reason, axis: .vertical)
                        .screenOnlyPlaceholder(String(localized: "신고 사유를 입력해 주세요 (1000자 이내)"), isShown: reason.isEmpty, alignment: .topLeading)
                        .accessibilityLabel(voiceOver("reading.discussion.reportReason", "신고 사유를 입력해 주세요 (1000자 이내)"))
                        .lineLimit(5...10)
                } header: {
                    Text(target.kind == .discussion ? String(localized: "글 신고 사유") : String(localized: "댓글 신고 사유"))
                        .accessibilityLabel(target.kind == .discussion ? voiceOver("reading.discussion.reportReason.discussion", "글 신고 사유") : voiceOver("reading.discussion.reportReason.comment", "댓글 신고 사유"))
                }
            }
            .disabled(model.isSubmittingReport || didSubmit)
            .voiceOverNavigationTitle(String(localized: "신고하기"), accessibilityTitle: voiceOver("reading.discussion.report", "신고하기"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { dismiss() }
                        .accessibilityLabel(voiceOver("reading.discussion.cancel", "취소"))
                        .disabled(model.isSubmittingReport || didSubmit)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task {
                            do {
                                try await model.submitReport(reason: trimmedReason, target: target)
                                didSubmit = true
                                resultMessage = String(localized: "접수한 내용은 운영자가 확인해요.")
                            } catch {
                                resultMessage = error.localizedDescription
                            }
                            showsResult = true
                        }
                    } label: {
                        Text("신고")
                    }
                    .disabled(trimmedReason.isEmpty || trimmedReason.count > 1000
                              || model.isSubmittingReport || didSubmit)
                    .accessibilityLabel(voiceOver("reading.discussion.submitReport", "신고 접수"))
                    .accessibilityValue(model.isSubmittingReport ? voiceOver("reading.discussion.submittingReport", "신고 접수 중") : "")
                }
            }
            .alert(didSubmit ? String(localized: "신고가 접수됐어요") : String(localized: "신고를 접수하지 못했어요"), isPresented: $showsResult) {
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
