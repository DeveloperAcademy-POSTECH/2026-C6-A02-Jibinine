import SwiftUI
import UIKit

struct ReadingDiscussionCardView: View {
    @ObservedObject var model: ReadingDiscussionsViewModel
    let discussion: Discussion
    @State private var commentInput = ""
    @State private var confirmsDeletion = false

    var body: some View {
        VStack(spacing: 0) {
            header
            List {
                Section {
                    VStack(alignment: .leading, spacing: 16) {
                        author(discussion.authorId)
                        VStack(alignment: .leading, spacing: 8) {
                            Text(discussion.title).font(Font.Pretendard.title2)
                            Text(discussion.body).font(Font.Pretendard.body)
                        }.foregroundStyle(Color.textPrimary).textSelection(.enabled)
                            .analyticsMask()
                    }.padding(.bottom, 4)
                }.listRowSeparator(.hidden).listRowBackground(Color.surfaceCard)
                    .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 0, trailing: 20))

                if !discussion.options.isEmpty { pollSection }

                ForEach(model.visibleComments) { comment in
                    VStack(alignment: .leading, spacing: 8) {
                        author(comment.authorId)
                        Text(comment.text).font(Font.Pretendard.body)
                            .foregroundStyle(Color.textPrimary).textSelection(.enabled)
                            .analyticsMask()
                    }.padding(.vertical, 4)
                }.listRowBackground(Color.surfaceCard)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 0)
            .listRowSpacing(8)
            .scrollDismissesKeyboard(.interactively)
            .background(Color.surfaceCard)
            commentComposer
        }
        .background(Color.surfaceCard, in: RoundedRectangle(cornerRadius: 16))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: Color.shadowCard, radius: 16, y: 4)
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

    private func author(_ id: String) -> some View {
        HStack(spacing: 8) {
            if let member = model.members[id] {
                if let character = RoomCardCharacter(participantColor: member.participant.color) {
                    Image(character.assetName).resizable().scaledToFit().frame(width: 24, height: 24)
                        .accessibilityHidden(true)
                }
                Text(member.user?.nickname ?? "")
                    .font(Font.Pretendard.body).foregroundStyle(Color.textSecondary)
            }
        }
    }

    private var pollSection: some View {
        Section {
            ForEach(discussion.options) { option in
                pollOption(option)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
            }
        } header: {
            HStack(spacing: 8) {
                ReadingDiscussionIcon("vote", size: 18)
                Text("투표").font(Font.Pretendard.label)
            }.foregroundStyle(Color.textAccent).textCase(nil)
        }
        .listRowBackground(Color.surfaceCard)
    }

    private func pollOption(_ option: Discussion.PollOption) -> some View {
        let selected = discussion.votes[model.userID] == option.id
        let showsResults = discussion.votes[model.userID] != nil
        return Button {
            Task { await model.vote(optionID: option.id) }
        } label: {
            HStack(spacing: 10) {
                ReadingDiscussionIcon(selected ? "circle-selected" : "circle", size: 24)
                    .foregroundStyle(Color.iconAccent)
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
                .background(Color.surfaceCanvas, in: RoundedRectangle(cornerRadius: 16))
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
        }.padding(20).background(Color.surfaceCard)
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
