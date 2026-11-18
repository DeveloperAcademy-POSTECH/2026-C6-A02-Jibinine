import SwiftUI

/// 생성·수정에서 같은 입력 화면을 사용한다. 투표가 시작되면 항목만 잠그고 제목·내용은 편집한다.
struct ReadingDiscussionComposerView: View {
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.voiceOverLocalization) private var voiceOver
    @ObservedObject var model: ReadingDiscussionsViewModel
    let composer: ReadingDiscussionComposer
    @State private var title: String
    @State private var content: String
    @State private var options: [Discussion.PollOption]
    @State private var includesPoll: Bool
    @State private var showsOptionLimit = false
    @FocusState private var focusedField: Field?
    /// 내용 입력칸 높이: 기본 96(약 4줄), 글자를 키우면 같은 줄 수가 보이도록 같이 커진다
    @ScaledMetric(relativeTo: .body) private var contentEditorHeight: CGFloat = 96

    private enum Field: Hashable { case title, content, option(String) }

    init(model: ReadingDiscussionsViewModel, composer: ReadingDiscussionComposer) {
        self.model = model; self.composer = composer
        _title = State(initialValue: composer.discussion.title)
        _content = State(initialValue: composer.discussion.body)
        _includesPoll = State(initialValue: !composer.discussion.options.isEmpty)
        _options = State(initialValue: composer.discussion.options.isEmpty
                         ? [.init(), .init()] : composer.discussion.options)
    }

    private var pollLocked: Bool { model.pollIsLocked(for: composer) }
    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (!includesPoll || ((2...8).contains(options.count)
                && options.allSatisfy { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("", text: $title)
                        .screenOnlyPlaceholder(String(localized: "제목"), isShown: title.isEmpty)
                        .accessibilityLabel(voiceOver("reading.discussion.titleField", "제목"))
                        .focused($focusedField, equals: .title)
                        .padding(.horizontal, 20)
                        .frame(minHeight: 52)
                        .background(Color.surfaceInput, in: RoundedRectangle(cornerRadius: 16))
                }.listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets()).listRowSeparator(.hidden)

                Section {
                    ZStack(alignment: .topLeading) {
                        if content.isEmpty {
                            Text("내용").foregroundStyle(Color.textTertiary)
                                .padding(.top, 8).padding(.leading, 5).allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                        TextEditor(text: $content)
                            .scrollContentBackground(.hidden)
                            .focused($focusedField, equals: .content)
                            .accessibilityLabel(voiceOver("reading.discussion.bodyField", "내용"))
                    }
                    .frame(height: contentEditorHeight)
                    .padding(.vertical, 12)
                    .padding(.horizontal, 20)
                    .background(Color.surfaceInput, in: RoundedRectangle(cornerRadius: 16))
                }.listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets()).listRowSeparator(.hidden)

                if includesPoll { pollSection }
                else {
                    Section {
                        Button {
                            includesPoll = true
                            focusedField = nil
                        } label: {
                            HStack(spacing: 8) {
                                Spacer()
                                ReadingDiscussionIcon("vote", size: 24)
                                Text("투표 만들기").font(Font.Pretendard.headline)
                                    .accessibilityLabel(voiceOver("reading.discussion.createPoll", "투표 만들기"))
                            }.foregroundStyle(Color.textAccent)
                        }
                    }.listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                }
            }
            .font(Font.Pretendard.body)
            .foregroundStyle(Color.textPrimary)
            .tint(Color.iconAccent)
            .scrollContentBackground(.hidden)
            .contentMargins(.horizontal, windowLayout.horizontalPadding, for: .scrollContent)
            .scrollDismissesKeyboard(.interactively)
            .listSectionSpacing(16)
            .background(Color.surfaceCanvas)
            .voiceOverNavigationTitle(String(localized: "대화의 장"), accessibilityTitle: voiceOver("reading.discussion.composer", "대화의 장"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { model.cancelComposing() } label: { Image(systemName: "xmark") }
                        .disabled(model.isSaving).accessibilityLabel(voiceOver("reading.discussion.close", "닫기"))
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        focusedField = nil
                        Task { await model.save(title: title, body: content,
                                                options: includesPoll ? options : [], composer: composer) }
                    } label: {
                        ReadingDiscussionIcon("check", size: 24)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(canSave ? Color.iconAccent : Color.iconSecondary)
                    .disabled(!canSave || model.isSaving)
                    .accessibilityLabel(voiceOver("reading.discussion.save", "저장"))
                    .accessibilityValue(model.isSaving ? voiceOver("reading.discussion.saving", "저장 중") : "")
                }
            }
            .disabled(model.isSaving)
            .interactiveDismissDisabled(model.isSaving)
            .task { if !composer.isEditing { focusedField = .title } }
            .onChange(of: pollLocked) { _, locked in
                // 편집 중 다른 참여자가 첫 표를 던졌다면 항목 초안은 서버 항목으로 되돌린다.
                guard locked, let original = model.discussions.first(where: { $0.id == composer.discussion.id }) else { return }
                options = original.options
                includesPoll = !original.options.isEmpty
            }
            .alert("투표 항목은 최대 8개예요.", isPresented: $showsOptionLimit) {
                Button("확인", role: .cancel) {}
            }
            .alert("저장하지 못했어요", isPresented: Binding(
                get: { model.errorMessage != nil }, set: { if !$0 { model.clearError() } }
            )) {
                Button("확인", role: .cancel) { model.clearError() }
            } message: { Text(model.errorMessage ?? "") }
        }
    }

    private var pollSection: some View {
        Section {
            ForEach($options) { $option in
                let index = options.firstIndex(where: { $0.id == option.id }) ?? 0
                TextField("", text: $option.text)
                    .screenOnlyPlaceholder(String(localized: "항목 \(index + 1)"), isShown: option.text.isEmpty)
                    .accessibilityLabel(voiceOver("reading.discussion.optionField", "항목 \(index + 1)"))
                    .focused($focusedField, equals: .option(option.id))
                    .padding(.horizontal, 20)
                    .frame(minHeight: 52)
                    .background(Color.surfaceInput, in: RoundedRectangle(cornerRadius: 16))
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 0))
                    .listRowSeparator(.hidden)
                    .disabled(pollLocked)
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        if !pollLocked, options.count > 2 {
                            Button(role: .destructive) {
                                guard !pollLocked, options.count > 2 else { return }
                                let optionID = option.id
                                options.removeAll { $0.id == optionID }
                            } label: {
                                Image(systemName: "trash")
                            }
                            .accessibilityLabel(voiceOver("reading.discussion.delete", "삭제하기"))
                        }
                    }
            }
            if !pollLocked {
                Button {
                    guard options.count < 8 else { showsOptionLimit = true; return } 
                    let option = Discussion.PollOption()
                    options.append(option)
                    focusedField = .option(option.id)
                } label: {
                    HStack(spacing: 8) {
                        Spacer()
                        ReadingDiscussionIcon("plus", size: 24)
                        Text("항목 추가하기").font(Font.Pretendard.headline)
                            .accessibilityLabel(voiceOver("reading.discussion.addOption", "항목 추가하기"))
                    }.foregroundStyle(Color.textAccent)
                }.listRowBackground(Color.surfaceCanvas).listRowInsets(EdgeInsets())
            }
        } header: {
            HStack(spacing: 8) {
                ReadingDiscussionIcon("vote", size: 24)
                Text("투표").font(Font.Pretendard.title2)
                    .accessibilityLabel(voiceOver("reading.discussion.poll", "투표"))
            }.foregroundStyle(Color.textPrimary).textCase(nil)
        }
        .listRowBackground(Color.clear)
    }
}

struct ReadingDiscussionIcon: View {
    let name: String
    let size: CGFloat
    init(_ name: String, size: CGFloat) { self.name = name; self.size = size }
    var body: some View {
        Image(name).renderingMode(.template).resizable().scaledToFit()
            .frame(width: size, height: size).accessibilityHidden(true)
    }
}
