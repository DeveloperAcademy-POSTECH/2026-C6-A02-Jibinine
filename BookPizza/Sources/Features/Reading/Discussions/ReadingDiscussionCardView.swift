import SwiftUI
import UIKit

struct ReadingDiscussionCardView: View {
    @ObservedObject var model: ReadingDiscussionsViewModel
    let discussion: Discussion
    @State private var commentInput = ""
    @State private var confirmsDeletion = false
    @State private var topOverscroll: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            header
            List {
                originalPost
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.surfaceCard)
                    .listRowInsets(EdgeInsets())

                Text("댓글 \(model.visibleComments.count)개")
                    .font(Font.Pretendard.label)
                    .foregroundStyle(Color.textTertiary)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 16, leading: 20, bottom: 8, trailing: 20))
                    .listRowBackground(Color.surfaceCanvas)

                ForEach(model.visibleComments) { comment in
                    VStack(alignment: .leading, spacing: 12) {
                        author(comment.authorId, isComment: true)
                        Text(comment.text).font(Font.Pretendard.body)
                            .foregroundStyle(Color.textPrimary).textSelection(.enabled)
                            .analyticsMask()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 16, leading: 20, bottom: 16, trailing: 20))
                    .listRowBackground(Color.surfaceCanvas)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .contentMargins(.all, 0, for: .scrollContent)
            .environment(\.defaultMinListRowHeight, 0)
            .listRowSpacing(0)
            .scrollDismissesKeyboard(.interactively)
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                max(0, -(geometry.contentOffset.y + geometry.contentInsets.top))
            } action: { _, height in
                topOverscroll = height
            }
            // 아래로 당겨 드러난 위쪽 빈 공간만 원글 배경과 맞춘다. 댓글 배경은 유지한다.
            .background(alignment: .top) {
                Color.surfaceCard.frame(height: topOverscroll)
            }
            .background(Color.surfaceCanvas)
            commentComposer
        }
        .background(Color.surfaceCard, in: RoundedRectangle(cornerRadius: 16))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: Color("color-primitive/common-500").opacity(0.5), radius: 40)
        .confirmationDialog("대화를 삭제할까요?", isPresented: $confirmsDeletion, titleVisibility: .visible) {
            Button("삭제하기", role: .destructive) { Task { await model.deleteSelected(expectedID: discussion.id) } }
            Button("취소", role: .cancel) {}
        }
    }

    private var header: some View {
        HStack {
            Button { model.close() } label: { ReadingDiscussionIcon("x", size: 24) }
                .frame(width: 44, height: 44).accessibilityLabel("대화 닫기")
            Spacer(minLength: 0)
            Text("대화의 장").font(Font.Pretendard.title2)
            Spacer(minLength: 0)
            if discussion.authorId == model.userID {
                Menu {
                    Button("글 수정하기") { model.beginEditing(expectedID: discussion.id) }
                    Button("삭제하기", role: .destructive) { confirmsDeletion = true }
                } label: { ReadingDiscussionIcon("more", size: 24).frame(width: 44, height: 44) }
                .disabled(model.isDeleting || model.isSaving).accessibilityLabel("내 대화 관리")
            } else { Color.clear.frame(width: 44, height: 44) }
        }
        .buttonStyle(.plain).foregroundStyle(Color.textPrimary)
        .padding(.horizontal, 10).padding(.top, 10)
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
                    Text(discussion.body).font(Font.Pretendard.body)
                }
                .foregroundStyle(Color.textPrimary)
                .textSelection(.enabled)
                .analyticsMask()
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
                    .analyticsMask()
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
        .accessibilityValue(showsResults
                            ? "\(discussion.voteCount(for: option.id))명, \(discussion.percentage(for: option.id))퍼센트"
                            : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var commentComposer: some View {
        HStack(alignment: .bottom, spacing: 12) {
            TextField("댓글 달기", text: $commentInput, axis: .vertical)
                .font(Font.Pretendard.body).foregroundStyle(Color.textPrimary)
                .tint(Color.iconAccent).lineLimit(1...3)
                .padding(.horizontal, 20).padding(.vertical, 16)
                .frame(minHeight: 52)
                .background(Color.surfaceInput, in: RoundedRectangle(cornerRadius: 16))
                .disabled(model.isSendingComment || model.isDeleting)
                .analyticsMask()
            Button {
                let text = commentInput
                Task {
                    let saved = await model.sendComment(text, discussionID: discussion.id)
                    if saved, commentInput == text { commentInput = "" }
                }
            } label: {
                if model.isSendingComment { ProgressView().tint(Color.iconOnAccent) }
                else { ReadingDiscussionIcon("arrow-up", size: 24).foregroundStyle(Color.iconOnAccent) }
            }
            .buttonStyle(.borderedProminent).buttonBorderShape(.circle).controlSize(.large)
            .tint(Color.actionPrimaryBackground)
            .frame(minWidth: 52, minHeight: 52)
            .disabled(commentInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                      || model.isSendingComment || model.isDeleting || model.members[model.userID] == nil)
            .accessibilityLabel("댓글 보내기")
        }.padding(20).background(Color.surfaceCanvas)
    }
}

/// 책 레이아웃은 유지하고 대화 카드만 도킹 키보드 위에 놓기 위한 겹침 높이를 전달한다.
struct ReadingDiscussionKeyboardObserver: UIViewRepresentable {
    let onChange: (CGFloat) -> Void
    func makeUIView(context: Context) -> ObserverView { ObserverView(onChange: onChange) }
    func updateUIView(_ view: ObserverView, context: Context) { view.onChange = onChange }

    final class ObserverView: UIView {
        var onChange: (CGFloat) -> Void
        private var keyboardFrame: CGRect = .null
        private var previousHeight: CGFloat = -1

        init(onChange: @escaping (CGFloat) -> Void) {
            self.onChange = onChange
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            NotificationCenter.default.addObserver(self, selector: #selector(keyboardChanged(_:)),
                                                   name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
            NotificationCenter.default.addObserver(self, selector: #selector(keyboardHidden),
                                                   name: UIResponder.keyboardWillHideNotification, object: nil)
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
        deinit { NotificationCenter.default.removeObserver(self) }
        override func layoutSubviews() { super.layoutSubviews(); publishHeight() }
        @objc private func keyboardChanged(_ notification: Notification) {
            keyboardFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect ?? .null
            publishHeight()
        }
        @objc private func keyboardHidden() { keyboardFrame = .null; publishHeight() }
        private func publishHeight() {
            guard let window else { return }
            let height: CGFloat
            if keyboardFrame.isNull { height = 0 }
            else {
                let inWindow = window.convert(keyboardFrame, from: window.screen.coordinateSpace)
                let local = convert(inWindow, from: window)
                height = local.maxY >= bounds.maxY - 1
                    ? max(0, bounds.maxY - max(local.minY, bounds.minY)) : 0
            }
            guard height != previousHeight else { return }
            previousHeight = height
            DispatchQueue.main.async { [weak self] in self?.onChange(height) }
        }
    }
}
