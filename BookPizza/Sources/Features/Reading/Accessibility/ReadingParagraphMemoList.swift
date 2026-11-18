import Combine
import SwiftUI
import UIKit

/// 시트가 완전히 열린 뒤에만 첫 메모로 초점을 옮겨 기본 제목 초점에 덮이지 않게 한다.
@MainActor
final class ReadingParagraphMemoPresentation: ObservableObject {
    @Published var isPresented = false
}

/// 목록 안에서 텍스트는 읽기 전용으로, 음성은 기존 재생 기능으로 확인한다.
/// 대화의 장은 목록을 닫은 다음 기존 카드/시트로 연결한다.
struct ReadingParagraphMemoList: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @ObservedObject var model: ReadingAnnotationsViewModel
    @ObservedObject var presentation: ReadingParagraphMemoPresentation
    let pageKey: String
    let memoIDs: [String]
    let onClose: () -> Void
    let onOpenDiscussion: (String) -> Void
    @State private var selectedTextID: String?
    @State private var hasFocusedFirstMemo = false
    @AccessibilityFocusState(for: .voiceOver) private var focusedItem: Focus?

    private enum Focus: Hashable { case memo(String), empty }

    private var items: [ReadingParagraphMemo] {
        let current = Dictionary(uniqueKeysWithValues: ReadingParagraphMemoSource.items(model: model, pageKey: pageKey).map { ($0.id, $0) })
        return memoIDs.compactMap { current[$0] }
    }

    var body: some View {
        NavigationStack {
            List {
                if items.isEmpty {
                    Text("이 위치에 남아 있는 메모가 없어요.")
                        .accessibilityLabel(voiceOver("reading.memo.list.empty", "이 위치에 남아 있는 메모가 없어요."))
                        .accessibilityFocused($focusedItem, equals: .empty)
                }
                ForEach(items) { memo in
                    Button {
                        switch memo.kind {
                        case .text: selectedTextID = memo.id
                        case .audio: model.toggleAudio(memo.sourceID)
                        case .discussion: onOpenDiscussion(memo.sourceID)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(memo.accessibilityLabel).font(Font.Pretendard.body)
                            if memo.kind == .text {
                                Text(memo.body).font(Font.Pretendard.caption)
                                    .foregroundStyle(Color.textSecondary).lineLimit(2)
                            } else if memo.kind == .audio {
                                Text(audioStatus(memo)).font(Font.Pretendard.caption)
                                    .foregroundStyle(Color.textSecondary)
                            }
                        }
                        .foregroundStyle(Color.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityLabel(memo.accessibilityReadingLabel(using: voiceOver))
                    .accessibilityValue(memo.kind == .audio ? audioAccessibilityStatus(memo) : "")
                    .accessibilityHint(hint(memo))
                    .accessibilityFocused($focusedItem, equals: .memo(memo.id))
                }
            }
            .voiceOverNavigationTitle(String(localized: "메모 \(items.count)개"), accessibilityTitle: voiceOver("reading.memo.list.title", "메모 \(items.count)개"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("닫기", action: onClose)
                        .accessibilityLabel(voiceOver("reading.memo.list.close", "메모 목록 닫기"))
                        .accessibilityHint(voiceOver("reading.memo.list.closeHint", "두 손가락으로 Z 모양을 그려도 닫을 수 있습니다."))
                }
            }
            .navigationDestination(isPresented: Binding(
                get: { selectedTextID != nil }, set: { if !$0 { selectedTextID = nil } }
            )) {
                ScrollView {
                    Text(items.first { $0.id == selectedTextID }?.body ?? String(localized: "삭제된 메모예요."))
                        .accessibilityLabel(items.first { $0.id == selectedTextID }?.body ?? voiceOver("reading.memo.deleted", "삭제된 메모예요."))
                        .font(Font.Pretendard.body).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(24)
                }
                .voiceOverNavigationTitle(String(localized: "텍스트 메모"), accessibilityTitle: voiceOver("reading.memo.text.title", "텍스트 메모"))
                .navigationBarTitleDisplayMode(.inline)
            }
        }
        .task(id: presentation.isPresented) {
            guard presentation.isPresented, !hasFocusedFirstMemo, UIAccessibility.isVoiceOverRunning else { return }
            hasFocusedFirstMemo = true
            focusedItem = items.first.map { .memo($0.id) } ?? .empty
        }
        .accessibilityAction(.escape) {
            // 상세 내용을 보고 있으면 목록으로, 목록에서는 원래 문단으로 돌아간다.
            if selectedTextID != nil { selectedTextID = nil }
            else { onClose() }
        }
    }

    private func audioStatus(_ memo: ReadingParagraphMemo) -> String {
        if model.loadingAudioID == memo.sourceID { return String(localized: "불러오는 중") }
        return model.playingAudioID == memo.sourceID ? String(localized: "재생 중, 중지하기") : String(localized: "재생하기")
    }

    private func audioAccessibilityStatus(_ memo: ReadingParagraphMemo) -> String {
        if model.loadingAudioID == memo.sourceID { return voiceOver("reading.memo.audio.loading", "불러오는 중") }
        return model.playingAudioID == memo.sourceID
            ? voiceOver("reading.memo.audio.playing", "재생 중, 중지하기")
            : voiceOver("reading.memo.audio.play", "재생하기")
    }

    private func hint(_ memo: ReadingParagraphMemo) -> String {
        switch memo.kind {
        case .text: voiceOver("reading.memo.text.hint", "두 번 탭하면 내용을 별도 화면에서 확인합니다.")
        case .audio: model.playingAudioID == memo.sourceID || model.loadingAudioID == memo.sourceID
            ? voiceOver("reading.memo.audio.stopHint", "두 번 탭하면 중지합니다.") : voiceOver("reading.memo.audio.playHint", "두 번 탭하면 재생합니다.")
        case .discussion: voiceOver("reading.memo.discussion.hint", "두 번 탭하면 대화의 장을 엽니다.")
        }
    }
}

@MainActor
enum ReadingParagraphMemoSource {
    static func items(model: ReadingAnnotationsViewModel, pageKey: String) -> [ReadingParagraphMemo] {
        guard model.areAnnotationsVisible else { return [] }
        func name(_ userID: String) -> String? {
            let nickname = model.discussions?.members[userID]?.user?.nickname.trimmingCharacters(in: .whitespacesAndNewlines)
            return nickname.flatMap { $0.isEmpty ? nil : $0 }
        }
        var items = model.annotations.compactMap { note -> ReadingParagraphMemo? in
            guard note.pageKey == pageKey, note.isValid, note.isText || note.attachment?.kind == .audio else { return nil }
            return ReadingParagraphMemo(
                id: "annotation:\(note.id)", sourceID: note.id, kind: note.isText ? .text : .audio,
                authorName: name(note.authorId), title: "", body: note.text,
                duration: note.attachment?.duration, x: note.x + note.width / 2, y: note.y + note.height / 2
            )
        }
        for discussion in model.discussions?.visibleDiscussions ?? [] where discussion.pageKey == pageKey && !discussion.isDeleting {
            items.append(ReadingParagraphMemo(
                id: "discussion:\(discussion.id)", sourceID: discussion.id, kind: .discussion,
                authorName: name(discussion.authorId), title: discussion.title, body: discussion.body,
                duration: nil, x: discussion.x, y: discussion.y
            ))
        }
        return items.sorted {
            if $0.y != $1.y { return $0.y < $1.y }
            if $0.x != $1.x { return $0.x < $1.x }
            return $0.id < $1.id
        }
    }
}
