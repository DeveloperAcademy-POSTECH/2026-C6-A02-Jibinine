import SwiftUI
import UIKit

struct ReadingDiscussionCardView: View {
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverEnabled
    @Environment(\.voiceOverLocalization) private var voiceOver
    @ObservedObject var model: ReadingDiscussionsViewModel
    let discussion: Discussion
    var keyboardOverlap: CGFloat = 0
    @State private var isScreenKeyboardVisible = false
    @State private var confirmsDeletion = false
    @State private var conversationContentHeight: CGFloat = 0
    @State private var commentScrollRequest = 0
    @State private var isAwaitingSentComment = false
    @State private var commentToDelete: DiscussionComment?
    @State private var reportTarget: DiscussionReport.Target?
    @FocusState private var isCommentFocused: Bool
    @AccessibilityFocusState(for: .voiceOver) private var isDiscussionTitleFocused: Bool
    private enum ScrollTarget { static let latestComment = "discussion-comments-bottom" }
    private var isCommentBusy: Bool { model.isSendingComment || model.isDeletingComment }
    // 외장 키보드의 작은 단축키 막대는 화면 키보드로 간주하지 않는다.
    private var shouldFollowLatestComment: Bool { isCommentFocused && (isScreenKeyboardVisible || keyboardOverlap > 100) }

    var body: some View {
        VStack(spacing: 0) {
            header
                .fixedSize(horizontal: false, vertical: true)
            conversationScroll
                .frame(minHeight: 0, maxHeight: .infinity)
            commentComposer
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
        }
        .background(Color.surfaceCard)
        // 카드 안에서만 탐색한다. 댓글 구독·키보드 갱신마다 제목으로 되돌리지는 않는다.
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .task(id: isVoiceOverEnabled) {
            guard isVoiceOverEnabled else { return }
            await Task.yield()
            guard !Task.isCancelled, model.selectedID == discussion.id else { return }
            isDiscussionTitleFocused = true
        }
        .accessibilityAction(.escape) {
            guard reportTarget == nil, model.composer == nil, !confirmsDeletion, commentToDelete == nil else { return }
            model.close()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { note in
            guard windowLayout.usesCompactLayout,
                  let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            isScreenKeyboardVisible = frame.height > 100
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            isScreenKeyboardVisible = false
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Color("color-primitive/common-500").opacity(0.5), radius: 40)
        .confirmationDialog(voiceOver("alert.discussion.delete.title", "대화를 삭제할까요?"), isPresented: $confirmsDeletion, titleVisibility: .visible) {
            Button(voiceOver("alert.delete", "삭제하기"), role: .destructive) { Task { await model.deleteSelected(expectedID: discussion.id) } }
            Button(voiceOver("alert.cancel", "취소"), role: .cancel) {}
        }
        .confirmationDialog(voiceOver("alert.comment.delete.title", "댓글을 삭제할까요?"), isPresented: Binding(
            get: { commentToDelete != nil },
            set: { if !$0 { commentToDelete = nil } }
        ), titleVisibility: .visible, presenting: commentToDelete) { comment in
            Button(voiceOver("alert.delete", "삭제하기"), role: .destructive) {
                Task { _ = await model.deleteComment(comment) }
            }
            Button(voiceOver("alert.cancel", "취소"), role: .cancel) {}
        }
        .sheet(item: $reportTarget) { target in
            ReadingDiscussionReportView(model: model, target: target)
        }
    }

    private var conversationScroll: some View {
        ScrollViewReader { proxy in
            GeometryReader { viewport in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        originalPost.background(Color.surfaceCard)
                        Text("댓글 \(model.visibleComments.count)개")
                            .accessibilityLabel(voiceOver("reading.discussion.commentCount", "댓글 \(model.visibleComments.count)개"))
                            .font(Font.Pretendard.label)
                            .foregroundStyle(Color.textTertiary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 8)
                        ForEach(model.visibleComments) { comment in
                            commentRow(comment)
                        }
                        Color.clear.frame(height: 1).id(ScrollTarget.latestComment)
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { conversationContentHeight = $0 }
                    // 키보드·포커스가 바뀌어도 원글을 아래로 재정렬하지 않는다.
                    // 최신 댓글 표시는 콘텐츠 정렬 변경 대신 스크롤 이동으로만 처리한다.
                    .frame(minHeight: viewport.size.height, alignment: .top)
                    .background(Color.surfaceCanvas)
                }
                .scrollDismissesKeyboard(.interactively)
                // 위쪽 바운스 영역도 원글과 같은 색으로 유지한다.
                // 스크롤 중 측정한 높이로 배경 레이아웃을 다시 바꾸지 않는다.
                .background(Color.surfaceCard)
                .onChange(of: shouldFollowLatestComment) { _, followsLatest in
                    if followsLatest && canScrollToLatest(in: viewport.size.height) { proxy.scrollTo(ScrollTarget.latestComment, anchor: .bottom) }
                }
                // 키보드 애니메이션·입력창 줄 수 변화로 줄어든 영역에서도 마지막 댓글을 유지한다.
                .onChange(of: viewport.size) { _, _ in
                    if shouldFollowLatestComment && canScrollToLatest(in: viewport.size.height) { proxy.scrollTo(ScrollTarget.latestComment, anchor: .bottom) }
                }
                .onChange(of: conversationContentHeight) { _, _ in
                    if windowLayout.usesCompactLayout && shouldFollowLatestComment && canScrollToLatest(in: viewport.size.height) {
                        proxy.scrollTo(ScrollTarget.latestComment, anchor: .bottom)
                    }
                }
                .onChange(of: model.visibleComments.last?.id) { _, _ in
                    let receivedSentComment = isAwaitingSentComment
                        && model.visibleComments.last?.authorId == model.userID
                    if (shouldFollowLatestComment || receivedSentComment) && canScrollToLatest(in: viewport.size.height) {
                        proxy.scrollTo(ScrollTarget.latestComment, anchor: .bottom)
                    }
                    if receivedSentComment { isAwaitingSentComment = false }
                }
                // 화면 키보드가 없어도 내가 보낸 댓글은 최신 위치로 이동한다.
                // 구독 반영이 전송 완료보다 빠른 경우에도 입력창 정리 후 한 번 더 맞춘다.
                .onChange(of: commentScrollRequest) { _, _ in
                    if canScrollToLatest(in: viewport.size.height) {
                        proxy.scrollTo(ScrollTarget.latestComment, anchor: .bottom)
                    }
                }
            }
        }
    }

    private func canScrollToLatest(in viewportHeight: CGFloat) -> Bool {
        !windowLayout.usesCompactLayout || conversationContentHeight > viewportHeight + 1
    }

    private func commentRow(_ comment: DiscussionComment) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            author(comment.authorId, isComment: true)
                .padding(.trailing, 44)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .trailing) { commentMenu(comment) }
            Text(comment.text).font(Font.Pretendard.body)
                .foregroundStyle(Color.textPrimary).textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20).padding(.vertical, 16)
        .background(Color.surfaceCanvas)
    }

    private var header: some View {
        HStack {
            Button { model.close() } label: { ReadingDiscussionIcon("x", size: 24) }
                .frame(width: 44, height: 44).accessibilityLabel(voiceOver("reading.discussion.closeCard", "대화 닫기"))
            Spacer(minLength: 0)
            Text("대화의 장").font(Font.Pretendard.title2)
                .accessibilityLabel(voiceOver("reading.discussion.composer", "대화의 장"))
            Spacer(minLength: 0)
            if discussion.authorId == model.userID {
                Menu {
                    Button {
                        model.beginEditing(expectedID: discussion.id)
                    } label: {
                        Text("글 수정하기")
                            .accessibilityLabel(Text(verbatim: voiceOver("reading.discussion.edit", "글 수정하기")))
                    }
                    Button(role: .destructive) {
                        confirmsDeletion = true
                    } label: {
                        Text("삭제하기")
                            .accessibilityLabel(Text(verbatim: voiceOver("reading.discussion.delete", "삭제하기")))
                    }
                } label: { ReadingDiscussionIcon("more", size: 24).frame(width: 44, height: 44) }
                .disabled(model.isDeleting || model.isSaving || isCommentBusy).accessibilityLabel(voiceOver("reading.discussion.manageOwn", "내 대화 관리"))
            } else {
                Menu {
                    Button(role: .destructive) {
                        reportTarget = DiscussionReport.Target(discussion: discussion)
                    } label: {
                        Text("신고하기")
                            .accessibilityLabel(Text(verbatim: voiceOver("reading.discussion.report", "신고하기")))
                    }
                } label: { ReadingDiscussionIcon("more", size: 24).frame(width: 44, height: 44) }
                .disabled(model.isDeleting).accessibilityLabel(voiceOver("reading.discussion.reportDiscussion", "대화 신고"))
            }
        }
        .buttonStyle(.plain).foregroundStyle(Color.textPrimary)
        .padding(.horizontal, 10).padding(.top, 10)
    }

    private func commentMenu(_ comment: DiscussionComment) -> some View {
        Menu {
            if comment.authorId == model.userID {
                Button(role: .destructive) {
                    commentToDelete = comment
                } label: {
                    Text("삭제하기")
                        .accessibilityLabel(Text(verbatim: voiceOver("reading.discussion.delete", "삭제하기")))
                }
            } else {
                Button(role: .destructive) {
                    reportTarget = DiscussionReport.Target(comment: comment, discussion: discussion)
                } label: {
                    Text("신고하기")
                        .accessibilityLabel(Text(verbatim: voiceOver("reading.discussion.report", "신고하기")))
                }
            }
        } label: {
            ReadingDiscussionIcon("more", size: 18).frame(width: 44, height: 44)
                .foregroundStyle(Color.textSecondary)
        }
        .disabled(model.isDeleting || isCommentBusy)
        .accessibilityLabel(comment.authorId == model.userID
            ? voiceOver("reading.discussion.manageOwnComment", "내 댓글 관리")
            : voiceOver("reading.discussion.reportComment", "댓글 신고"))
    }

    /// 원글은 기존 크기로, 댓글 작성자는 더 작은 캐릭터·닉네임으로 구분한다.
    private func author(_ id: String, isComment: Bool = false) -> some View {
        HStack(spacing: isComment ? 5 : 8) {
            if let member = model.members[id] {
                if let character = RoomCardCharacter(participantColor: member.participant.color) {
                    Image(character.assetName).resizable().scaledToFit()
                        .frame(width: isComment ? 20 : 24, height: isComment ? 20 : 24)
                        .accessibilityHidden(true)
                }
                Text(member.user?.nickname ?? "")
                    .font(isComment ? Font.Pretendard.caption : Font.Pretendard.body)
                    .foregroundStyle(Color.textSecondary)
            }
        }
    }

    /// 원글과 투표는 같은 배경에 묶고, 그 아래부터 댓글 배경으로 전환한다.
    private var originalPost: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 16) {
                author(discussion.authorId)
                VStack(alignment: .leading, spacing: 8) {
                    Text(discussion.title).font(Font.Pretendard.title2)
                        .tracking(-0.36)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($isDiscussionTitleFocused)
                    Text(discussion.body).font(Font.Pretendard.body)
                }
                .foregroundStyle(Color.textPrimary)
                .textSelection(.enabled)
            }
            if !discussion.options.isEmpty { pollSection }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 20)
    }

    private var pollSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                ReadingDiscussionIcon("vote", size: 18)
                Text("투표").font(Font.Pretendard.label)
                    .accessibilityLabel(voiceOver("reading.discussion.poll", "투표"))
            }.foregroundStyle(Color.textAccent)
            VStack(spacing: 8) {
                ForEach(discussion.options) { option in
                    pollOption(option)
                }
            }
        }
    }

    private func pollOption(_ option: Discussion.PollOption) -> some View {
        let selected = discussion.votes[model.userID] == option.id
        let showsResults = discussion.votes[model.userID] != nil
        return Button {
            Task { await model.vote(optionID: option.id) }
        } label: {
            HStack(spacing: 10) {
                ReadingDiscussionIcon(selected ? "circle-selected" : "circle", size: 24)
                    .foregroundStyle(selected ? Color.iconAccent : Color.iconAccentMuted)
                Text(option.text).font(Font.Pretendard.body)
                    .foregroundStyle(Color.textPrimary).multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                if showsResults {
                    Text("\(discussion.voteCount(for: option.id))명 · \(discussion.percentage(for: option.id))%")
                        .font(Font.Pretendard.caption2).foregroundStyle(Color.textSecondary)
                        .monospacedDigit().fixedSize()
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background {
                GeometryReader { geometry in
                    if showsResults {
                        Color.selectionChipBackgroundDefault
                            .frame(width: geometry.size.width * CGFloat(discussion.voteCount(for: option.id))
                                   / CGFloat(max(discussion.totalVotes, 1)))
                    }
                }.background(Color.surfaceEmphasized)
            }
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .disabled(model.isVoting || model.isDeleting || model.members[model.userID] == nil)
        .accessibilityLabel(option.text)
        .accessibilityValue(showsResults
            ? voiceOver("reading.discussion.voteResult", "\(discussion.voteCount(for: option.id))명, \(discussion.percentage(for: option.id))퍼센트")
            : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var commentComposer: some View {
        HStack(alignment: .bottom, spacing: 12) {
            TextField("", text: $model.commentDraft, axis: .vertical)
                .screenOnlyPlaceholder("댓글 달기", isShown: model.commentDraft.isEmpty, alignment: .topLeading)
                .accessibilityLabel(voiceOver("reading.discussion.commentField", "댓글 달기"))
                .focused($isCommentFocused)
                .font(Font.Pretendard.body).foregroundStyle(Color.textPrimary)
                .tint(Color.iconAccent).lineLimit(1...3)
                .padding(.horizontal, 20).padding(.vertical, 16)
                .frame(minHeight: 52)
                .background(Color.surfaceInputOnCard, in: RoundedRectangle(cornerRadius: 16))
                // 전송 중 입력창을 비활성화하면 포커스·키보드 높이가 흔들릴 수 있다.
                .disabled(model.isDeletingComment || model.isDeleting)
            Button {
                let text = model.commentDraft
                isAwaitingSentComment = true
                Task {
                    let saved = await model.sendComment(text, discussionID: discussion.id)
                    guard model.selectedID == discussion.id else { return }
                    if saved {
                        if model.commentDraft == text { model.commentDraft = "" }
                        commentScrollRequest += 1
                    } else {
                        isAwaitingSentComment = false
                    }
                }
            } label: {
                if isCommentBusy { ProgressView().tint(Color.iconOnAccent) }
                else { ReadingDiscussionIcon("arrow-up", size: 24).foregroundStyle(Color.iconOnAccent) }
            }
            .buttonStyle(.borderedProminent).buttonBorderShape(.circle).controlSize(.large)
            .tint(Color.actionPrimaryBackground)
            .frame(minWidth: 52, minHeight: 52)
            .disabled(model.commentDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                      || model.commentDraft.count > 2000
                      || isCommentBusy || model.isDeleting || model.members[model.userID] == nil)
            .accessibilityLabel(voiceOver("reading.discussion.sendComment", "댓글 보내기"))
            .accessibilityValue(isCommentBusy ? voiceOver("reading.discussion.commentBusy", "댓글 처리 중") : "")
        }
        .padding(20).background(Color.surfaceCanvas)
    }
}

/// 책 레이아웃은 유지하고 대화 카드만 도킹 키보드 위에 놓기 위한 겹침 높이를 전달한다.
struct ReadingDiscussionKeyboardObserver: UIViewRepresentable {
    let onChange: (CGFloat) -> Void
    func makeUIView(context: Context) -> ObserverView { ObserverView(onChange: onChange) }
    func updateUIView(_ view: ObserverView, context: Context) { view.onChange = onChange }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: ObserverView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }

    final class ObserverView: UIView {
        var onChange: (CGFloat) -> Void
        private let keyboardSpace = KeyboardSpaceView()
        private var previousHeight: CGFloat = -1

        init(onChange: @escaping (CGFloat) -> Void) {
            self.onChange = onChange
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            // 화면 방향·창 위치에 따른 알림 좌표 대신 실제 키보드 위쪽 경계를 사용한다.
            keyboardLayoutGuide.usesBottomSafeArea = false
            keyboardSpace.translatesAutoresizingMaskIntoConstraints = false
            keyboardSpace.onHeightChange = { [weak self] height in self?.publishHeight(height) }
            addSubview(keyboardSpace)
            NSLayoutConstraint.activate([
                keyboardSpace.topAnchor.constraint(equalTo: keyboardLayoutGuide.topAnchor),
                keyboardSpace.bottomAnchor.constraint(equalTo: bottomAnchor),
                keyboardSpace.leadingAnchor.constraint(equalTo: leadingAnchor),
                keyboardSpace.trailingAnchor.constraint(equalTo: trailingAnchor),
            ])
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        private func publishHeight(_ height: CGFloat) {
            guard abs(height - previousHeight) > 0.5 else { return }
            previousHeight = height
            // SwiftUI 레이아웃 도중 상태를 바꾸지 않도록 다음 메인 큐에서 전달한다.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.window != nil else { return }
                self.onChange(self.previousHeight)
            }
        }

        private final class KeyboardSpaceView: UIView {
            var onHeightChange: ((CGFloat) -> Void)?

            override func layoutSubviews() {
                super.layoutSubviews()
                guard window != nil else { return }
                onHeightChange?(bounds.height)
            }
        }
    }
}
