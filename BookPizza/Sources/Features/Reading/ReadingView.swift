//
//  ReadingView.swift
//  BookPizza
//
//  Created by Jeongbin on 10/11/26.
//

import SwiftUI
import UIKit

struct ReadingView: View {
    let book: Book
    let documentURL: URL?
    @StateObject private var epubLoader = EPUBDocumentLoader()
    @StateObject private var annotations: ReadingAnnotationsViewModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var windowSize: CGSize?
    @State private var participant: Participant
    @State private var pageInput = ""
    @State private var pageErrorMessage = ""
    @State private var showsPageError = false
    @FocusState private var isPageInputFocused: Bool

    /// documentURL을 넘기면 해당 EPUB을 열고, 생략하면 제공된 Sample.epub을 사용.
    init(book: Book, participant: Participant, documentURL: URL? = nil,
         annotationService: (any AnnotationService)? = nil) {
        self.book = book
        self.documentURL = documentURL ?? Bundle.main.url(forResource: "Sample", withExtension: "epub")
        _participant = State(initialValue: participant)
        _annotations = StateObject(wrappedValue: ReadingAnnotationsViewModel(
            bookID: book.id, participant: participant,
            service: annotationService ?? FirestoreAnnotationService()
        ))
    }

    // 종이책 쪽수가 아닌 실제 EPUB 고정 레이아웃의 측정값.
    private var pageCount: Int { epubLoader.document?.pageCount ?? 0 }

    // 저장된 0은 '아직 읽지 않음'이므로 화면에서는 1쪽 표시
    private var displayedPage: Int {
        guard pageCount > 0 else { return 0 }
        return min(max(participant.currentPage, 1), pageCount)
    }

    // 모델의 페이지 번호 ↔ 리더의 0-based 페이지 인덱스 변환
    // 별도 페이지 상태를 저장하지 않고 participant에 직접 연결
    private var pageIndexBinding: Binding<Int> {
        Binding(
            get: {
                max(displayedPage - 1, 0)
            },
            set: { pageIndex in
                guard pageCount > 0 else { return }
                annotations.finishEditing()
                participant.currentPage = min(
                    max(pageIndex + 1, 1),
                    pageCount
                )
            }
        )
    }

    var body: some View {
        GeometryReader { geometry in
            let size = windowSize ?? geometry.size
            let displaysTwoPages = size.width > size.height

            VStack(spacing: 16) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(epubLoader.document?.title ?? "EPUB 읽기").font(.headline)
                        Text(pageCount > 0 ? "\(displayedPage)/\(pageCount)쪽" : "책을 준비하고 있어요")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    annotationTools
                }
                .padding(.horizontal)
                .onTapGesture {
                    isPageInputFocused = false
                }

                annotationStatus

                readerContent(displaysTwoPages: displaysTwoPages)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .simultaneousGesture(TapGesture().onEnded {
                        isPageInputFocused = false
                    })

                if documentURL != nil, pageCount > 0 {
                    pageControls(displaysTwoPages: displaysTwoPages)
                        .padding(.bottom, 12)
                }
            }
            .task(id: annotationScope(displaysTwoPages: displaysTwoPages)) {
                annotations.observe(annotationScope(displaysTwoPages: displaysTwoPages))
            }
        }
        .background {
            ReadingWindowSizeObserver { windowSize = $0 }
        }
        .task(id: documentURL) {
            if let documentURL { await epubLoader.load(url: documentURL) }
        }
        .onChange(of: epubLoader.document?.id) { _, _ in
            if pageCount > 0 {
                participant.currentPage = min(max(participant.currentPage, 1), pageCount)
            }
        }
        .onAppear {
            pageInput = String(displayedPage)
        }
        .onChange(of: displayedPage) { _, page in
            annotations.finishEditing()
            if !isPageInputFocused {
                pageInput = String(page)
            }
        }
        .onChange(of: isPageInputFocused) { _, _ in
            pageInput = String(displayedPage)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in
            isPageInputFocused = false
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { annotations.finishEditing() }
        }
        .onDisappear { annotations.stopObserving() }
        .sheet(item: Binding(
            get: { annotations.inspectedAnnotation },
            set: { _ in annotations.dismissInspection() }
        )) { note in
            NavigationStack {
                ScrollView {
                    Text(note.text)
                        .font(.title3)
                        .foregroundStyle(Color(annotations.displayColor(for: note).annotationUIColor))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(24)
                }
                .navigationTitle("참여자의 메모")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("닫기") { annotations.dismissInspection() }
                    }
                }
            }
        }
        .alert("페이지를 확인해 주세요", isPresented: $showsPageError) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(pageErrorMessage)
        }
    }

    private var annotationTools: some View {
        HStack(spacing: 8) {
            Button {
                isPageInputFocused = false
                annotations.setTool(.read)
            } label: {
                Image(systemName: "hand.draw")
                    .frame(width: 44, height: 44)
                    .background(annotations.tool == .read ? Color.secondary.opacity(0.15) : .clear, in: Circle())
            }
            .accessibilityLabel("읽기 모드, 페이지 넘기기")
            Button {
                isPageInputFocused = false
                annotations.setTool(.text)
            } label: {
                Image(systemName: "textformat")
                    .frame(width: 44, height: 44)
                    .background(annotations.tool == .text ? Color(annotations.color.annotationUIColor).opacity(0.2) : .clear,
                                in: Circle())
            }
            .accessibilityLabel("텍스트 메모 추가")
            if annotations.selectedID != nil {
                Button("완료") { annotations.setTool(.read) }
                    .frame(minWidth: 44, minHeight: 44)
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color(annotations.color.annotationUIColor))
        .disabled(epubLoader.document == nil)
    }

    @ViewBuilder
    private var annotationStatus: some View {
        if let message = annotations.errorMessage {
            HStack(alignment: .top, spacing: 12) {
                Text(message).font(.caption).foregroundStyle(.red)
                Spacer(minLength: 0)
                Button("재시도") { annotations.retry() }.font(.caption)
                    .frame(minHeight: 44)
            }.padding(.horizontal)
        } else if annotations.tool == .text || annotations.pendingCount > 0 {
            Text(annotations.pendingCount > 0
                 ? "메모 \(annotations.pendingCount)개 동기화 중 · 연결되면 방에 공유돼요"
                 : "페이지의 원하는 곳을 눌러 메모를 남겨보세요. 내 메모만 수정할 수 있어요.")
                .font(.caption).foregroundStyle(.secondary).padding(.horizontal)
        }
    }

    private func annotationScope(displaysTwoPages: Bool) -> AnnotationScope? {
        guard let document = epubLoader.document, document.pageCount > 0 else { return nil }
        let index = displayedPage - 1
        let first = displaysTwoPages ? index - index % 2 : index
        let end = min(first + (displaysTwoPages ? 2 : 1), document.pageCount)
        return AnnotationScope(roomId: participant.roomId, bookId: book.id, editionID: document.editionID,
                               pageKeys: (first..<end).map { document.annotationPageKey(at: $0) })
    }

    @ViewBuilder
    private func readerContent(displaysTwoPages: Bool) -> some View {
        if let documentURL {
            if let document = epubLoader.document {
                EPUBReaderView(
                    document: document,
                    currentPageIndex: pageIndexBinding,
                    annotations: annotations,
                    displaysTwoPages: displaysTwoPages,
                    animatesPageChanges: !isPageInputFocused
                )
                .id("\(document.id)-\(displaysTwoPages)")
            } else if let message = epubLoader.errorMessage {
                ContentUnavailableView {
                    Label("EPUB을 열 수 없어요", systemImage: "book.closed")
                } description: {
                    Text(message)
                } actions: {
                    Button("다시 시도") {
                        Task { await epubLoader.load(url: documentURL, force: true) }
                    }
                }
            } else {
                ZStack {
                    if let controller = epubLoader.preparationController {
                        EPUBPreparationView(controller: controller)
                            .id(ObjectIdentifier(controller))
                    }
                    Rectangle().fill(.background)
                    VStack(spacing: 12) {
                        ProgressView()
                        Text(epubLoader.progress).font(.subheadline)
                        Text("첫 준비 후에는 회전해도 본문을 다시 나누지 않아요.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding()
                }
            }
        } else {
            ContentUnavailableView("Sample.epub을 찾을 수 없어요", systemImage: "book.closed")
        }
    }

    private func pageControls(displaysTwoPages: Bool) -> some View {
        HStack(spacing: 4) {
            Button {
                movePage(by: -1, displaysTwoPages: displaysTwoPages)
            } label: {
                Image(systemName: "chevron.left")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .disabled(adjacentPage(by: -1, displaysTwoPages: displaysTwoPages) == nil)
            .accessibilityLabel(displaysTwoPages ? "이전 펼침" : "이전 페이지")

            pageNumberControl(displaysTwoPages: displaysTwoPages)

            Button {
                movePage(by: 1, displaysTwoPages: displaysTwoPages)
            } label: {
                Image(systemName: "chevron.right")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .disabled(adjacentPage(by: 1, displaysTwoPages: displaysTwoPages) == nil)
            .accessibilityLabel(displaysTwoPages ? "다음 펼침" : "다음 페이지")
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color(red: 0.60, green: 0.39, blue: 0.26))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Color(red: 0.90, green: 0.86, blue: 0.82),
            in: Capsule()
        )
    }

    private func pageNumberControl(displaysTwoPages: Bool) -> some View {
        let label = pageLabel(displaysTwoPages: displaysTwoPages)
        let width = displaysTwoPages ? max(96, CGFloat(label.count) * 12) : 64

        // 입력 필드는 계속 유지해 숫자를 누르는 즉시 포커스를 받을 수 있게 함.
        return TextField("쪽", text: $pageInput)
            .keyboardType(.numberPad)
            .multilineTextAlignment(.center)
            .monospacedDigit()
            .frame(width: width, height: 44)
            .focused($isPageInputFocused)
            .onChange(of: pageInput) { _, input in
                let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
                guard isPageInputFocused,
                      pageCount > 0,
                      let page = Int(text),
                      (1...pageCount).contains(page) else { return }

                participant.currentPage = page
            }
            .onSubmit {
                moveToTypedPage()
            }
            .opacity(isPageInputFocused ? 1 : 0)
            .allowsHitTesting(isPageInputFocused)
            .accessibilityHidden(!isPageInputFocused)
            .accessibilityLabel("이동할 페이지")
            .overlay {
                if !isPageInputFocused {
                    Button {
                        annotations.setTool(.read)
                        pageInput = String(displayedPage)
                        isPageInputFocused = true
                    } label: {
                        Text(label)
                            .monospacedDigit()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("페이지 선택")
                    .accessibilityValue(label)
                }
            }
            .disabled(pageCount <= 0)
    }

    private func pageLabel(displaysTwoPages: Bool) -> String {
        guard displaysTwoPages, pageCount > 0 else {
            return String(displayedPage)
        }

        let first = displayedPage - (displayedPage - 1) % 2
        let last = first < pageCount ? first + 1 : first
        return first == last ? String(first) : "\(first)–\(last)"
    }

    private func adjacentPage(by direction: Int, displaysTwoPages: Bool) -> Int? {
        guard pageCount > 0 else { return nil }

        // 가로는 현재 펼침의 시작 쪽수(1, 3, 5, ...)에서 이전/다음 펼침으로 이동.
        let firstPage = displaysTwoPages
            ? displayedPage - (displayedPage - 1) % 2
            : displayedPage
        let step = displaysTwoPages ? 2 : 1
        let target = firstPage + direction * step

        guard (1...pageCount).contains(target) else { return nil }
        return target
    }

    private func movePage(by direction: Int, displaysTwoPages: Bool) {
        guard let page = adjacentPage(
            by: direction,
            displaysTwoPages: displaysTwoPages
        ) else { return }

        annotations.setTool(.read)
        participant.currentPage = page
        pageInput = String(page)
        isPageInputFocused = false
    }

    private func moveToTypedPage() {
        let text = pageInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard pageCount > 0,
              let page = Int(text),
              (1...pageCount).contains(page) else {
            pageInput = String(displayedPage)
            isPageInputFocused = false
            pageErrorMessage = "1부터 \(pageCount)까지 입력해 주세요."
            showsPageError = true
            return
        }

        annotations.setTool(.read)
        participant.currentPage = page
        pageInput = String(page)
        isPageInputFocused = false
    }
}

#Preview("세로", traits: .portrait) {
    NavigationStack {
        ReadingView(
            book: .mock,
            participant: Participant(
                roomId: "room-1",
                userId: "user-1",
                color: .color1
            ),
            annotationService: MockAnnotationService()
        )
    }
}

#Preview("가로", traits: .landscapeLeft) {
    NavigationStack {
        ReadingView(
            book: .mock,
            participant: Participant(
                roomId: "room-1",
                userId: "user-1",
                color: .color1
            ),
            annotationService: MockAnnotationService()
        )
    }
}
