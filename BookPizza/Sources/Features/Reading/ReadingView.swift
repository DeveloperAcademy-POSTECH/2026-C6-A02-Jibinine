//
//  ReadingView.swift
//  BookPizza
//
//  Created by Jeongbin on 10/11/26.
//

import SwiftUI
import UIKit
#if DEBUG
import Combine
#endif

struct ReadingView: View {
    let book: Book
    let documentURL: URL?
    @StateObject private var epubLoader = EPUBDocumentLoader()
    @StateObject private var annotations: ReadingAnnotationsViewModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @State private var windowSize: CGSize?
    @State private var participant: Participant
    @State private var pageInput = ""
    @State private var pageErrorMessage = ""
    @State private var showsPageError = false
    @FocusState private var isPageInputFocused: Bool

    init(book: Book, participant: Participant, documentURL: URL? = nil) {
        self.book = book
        self.documentURL = documentURL ?? Bundle.main.url(forResource: "Sample", withExtension: "epub")
        _participant = State(initialValue: participant)
        _annotations = StateObject(wrappedValue: Self.makeAnnotations(bookID: book.id, participant: participant))
    }

    private static func makeAnnotations(bookID: String, participant: Participant) -> ReadingAnnotationsViewModel {
        #if DEBUG
        if ReadingPreviewStore.isRunning {
            let store = ReadingPreviewStore(participant: participant)
            return ReadingAnnotationsViewModel(bookID: bookID, participant: participant,
                                               service: store, mediaService: store)
        }
        #endif
        return ReadingAnnotationsViewModel(
            bookID: bookID, participant: participant,
            service: FirestoreAnnotationService(),
            mediaService: FirebaseAnnotationMediaService(userID: participant.userId)
        )
    }

    // 종이책 쪽수가 아닌 실제 EPUB 고정 레이아웃의 측정값.
    private var pageCount: Int { epubLoader.document?.pageCount ?? 0 }

    // 저장된 0은 '아직 읽지 않음'이므로 화면에서는 1쪽 표시
    private var displayedPage: Int {
        guard pageCount > 0 else { return 0 }
        return min(max(participant.currentPage, 1), pageCount)
    }

    // 모델의 페이지 번호 ↔ 리더의 0-based 페이지 인덱스 변환
    private var pageIndexBinding: Binding<Int> {
        Binding(
            get: {
                max(displayedPage - 1, 0)
            },
            set: { pageIndex in
                guard pageCount > 0 else { return }
                participant.currentPage = min(
                    max(pageIndex + 1, 1),
                    pageCount
                )
                annotations.finishEditing()
            }
        )
    }

    var body: some View {
        GeometryReader { geometry in
            let size = windowSize ?? geometry.size
            let displaysTwoPages = size.width > size.height

            VStack(spacing: 16) {
                readerContent(displaysTwoPages: displaysTwoPages)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .simultaneousGesture(TapGesture().onEnded {
                        if isPageInputFocused { isPageInputFocused = false }
                    }, isEnabled: isPageInputFocused)

                if documentURL != nil, pageCount > 0 {
                    pageControls(displaysTwoPages: displaysTwoPages)
                        .padding(.bottom, 12)
                }
            }
            // 오류 표시 여부도 본문 높이와 페이지 배율을 바꾸지 않게 별도 레이어로 올린다.
            .overlay(alignment: .top) {
                annotationStatus.background(.background)
            }
            .task(id: annotationScope(displaysTwoPages: displaysTwoPages)) {
                annotations.observe(annotationScope(displaysTwoPages: displaysTwoPages))
            }
        }
        // 본문과 메모는 고정된 같은 캔버스. 키보드는 그 위를 덮고 책을 축소/이동시키지 않는다.
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .background {
            ReadingWindowSizeObserver { windowSize = $0 }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ReadingToolbar(
                title: book.title,
                pageStatus: pageCount > 0 ? "\(displayedPage)/\(pageCount)쪽" : "",
                availableWidth: windowSize?.width ?? 834,
                isReady: epubLoader.document != nil,
                areAnnotationsVisible: annotations.areAnnotationsVisible,
                isTextToolSelected: annotations.tool == .text,
                isDrawToolSelected: annotations.tool == .draw,
                isEraseToolSelected: annotations.tool == .erase,
                isImageToolSelected: annotations.tool == .image,
                isAudioToolSelected: annotations.tool == .audio,
                onBack: {
                    isPageInputFocused = false
                    annotations.finishEditing()
                    dismiss()
                },
                onText: {
                    isPageInputFocused = false
                    annotations.setTool(.text)
                },
                onDraw: {
                    isPageInputFocused = false
                    annotations.setTool(.draw)
                },
                onErase: {
                    isPageInputFocused = false
                    annotations.setTool(.erase)
                },
                onImage: {
                    isPageInputFocused = false
                    annotations.setTool(.image)
                },
                onAudio: {
                    isPageInputFocused = false
                    annotations.setTool(.audio)
                },
                onRead: {
                    isPageInputFocused = false
                    annotations.setTool(.read)
                },
                onToggleAnnotations: {
                    isPageInputFocused = false
                    annotations.toggleAnnotationsVisibility()
                }
            )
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
            if isPageInputFocused { isPageInputFocused = false }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { annotations.finishEditing(); annotations.stopAudio() }
        }
        .onDisappear { annotations.stopObserving() }
        .sheet(item: Binding(
            get: { annotations.inspectedAnnotation },
            set: { _ in annotations.dismissInspection() }
        )) { note in
            NavigationStack {
                ScrollView {
                    if note.attachment?.kind == .image {
                        ReadingAttachmentImage(note: note, model: annotations).padding(24)
                    } else {
                        Text(note.text)
                            .font(.title3)
                            .foregroundStyle(Color(annotations.displayColor(for: note).annotationUIColor))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(24)
                    }
                }
                .navigationTitle("메모")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("닫기") { annotations.dismissInspection() }
                    }
                }
            }
        }
        .sheet(item: Binding(
            get: { annotations.attachmentPlacement },
            set: { _ in annotations.dismissAttachmentPlacement() }
        )) { placement in
            attachmentComposer(for: placement)
        }
        .alert("페이지를 확인해 주세요", isPresented: $showsPageError) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(pageErrorMessage)
        }
    }

    @ViewBuilder
    private func attachmentComposer(for placement: AnnotationPlacement) -> some View {
        switch placement.kind {
        case .image:
            ImageMemoAttachmentView(onSave: { file in
                guard annotations.attachmentPlacement?.id == placement.id else {
                    file.removeTemporaryFile()
                    return false
                }
                let saved = await annotations.saveAttachment(file, at: placement)
                if saved { annotations.dismissAttachmentPlacement() }
                return saved
            }, onCancel: { annotations.dismissAttachmentPlacement() })
        case .audio:
            AudioMemoRecordingView(color: Color(annotations.color.annotationUIColor), onSave: { file in
                guard annotations.attachmentPlacement?.id == placement.id else {
                    file.removeTemporaryFile()
                    return false
                }
                let saved = await annotations.saveAttachment(file, at: placement)
                if saved { annotations.dismissAttachmentPlacement() }
                return saved
            }, onCancel: { annotations.dismissAttachmentPlacement() })
        }
    }

    @ViewBuilder
    private var annotationStatus: some View {
        if annotations.areAnnotationsVisible, let message = annotations.errorMessage {
            HStack(alignment: .top, spacing: 12) {
                Text(message).font(.caption).foregroundStyle(.red)
                Spacer(minLength: 0)
                Button("재시도") { annotations.retry() }.font(.caption)
                    .frame(minHeight: 44)
            }.padding(.horizontal)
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
                    Label("책을 열지 못했어요", systemImage: "book.closed")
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
                    ProgressView()
                }
            }
        } else {
            ContentUnavailableView("책 파일이 없어요", systemImage: "book.closed")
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

#if DEBUG
@MainActor
private final class ReadingPreviewStore: AnnotationService, AnnotationMediaService {
    static var isRunning: Bool {
        ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
    }

    private let participant: Participant
    private let documents = CurrentValueSubject<[String: Annotation], Never>([:])
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("reading-preview-\(UUID().uuidString)", isDirectory: true)
    private var files: [String: URL] = [:]

    init(participant: Participant) { self.participant = participant }

    deinit { try? FileManager.default.removeItem(at: directory) }

    func observeColors(roomID: String, viewerID: String,
                       onChange: @escaping @MainActor (Result<[String: ParticipantColor], Error>) -> Void) -> AnyCancellable {
        guard roomID == participant.roomId, viewerID == participant.userId else {
            onChange(.failure(AnnotationError.notOwner))
            return AnyCancellable {}
        }
        onChange(.success([participant.userId: participant.color]))
        return AnyCancellable {}
    }

    func observe(scope: AnnotationScope, viewerID: String,
                 onChange: @escaping @MainActor (Result<[Annotation], Error>) -> Void) -> AnyCancellable {
        guard scope.roomId == participant.roomId, viewerID == participant.userId else {
            onChange(.failure(AnnotationError.notOwner))
            return AnyCancellable {}
        }
        return documents.sink { values in
            onChange(.success(values.values.filter(scope.contains)))
        }
    }

    func create(_ annotation: Annotation, actorID: String) async throws {
        try validate(annotation, actorID: actorID)
        guard documents.value[annotation.id] == nil else { throw AnnotationError.invalidData }
        store(annotation)
    }

    func update(_ annotation: Annotation, actorID: String) async throws {
        try validate(annotation, actorID: actorID)
        guard let original = documents.value[annotation.id], original.authorId == actorID,
              original.bookId == annotation.bookId, original.editionID == annotation.editionID,
              original.pageKey == annotation.pageKey else { throw AnnotationError.invalidData }
        store(annotation)
    }

    func delete(_ annotation: Annotation, actorID: String) async throws {
        guard actorID == participant.userId, annotation.authorId == actorID,
              annotation.roomId == participant.roomId else { throw AnnotationError.notOwner }
        var values = documents.value
        values[annotation.id] = nil
        documents.send(values)
    }

    func upload(_ file: AnnotationMediaFile, path: String) async throws {
        try validate(path: path)
        guard path.hasSuffix(file.kind == .image ? ".jpg" : ".m4a") else { throw AnnotationError.invalidData }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(file.kind == .image ? "jpg" : "m4a")
        try FileManager.default.copyItem(at: file.url, to: destination)
        if let previous = files[path] { try? FileManager.default.removeItem(at: previous) }
        files[path] = destination
    }

    func localFile(path: String) async throws -> URL {
        try validate(path: path)
        guard let url = files[path], FileManager.default.fileExists(atPath: url.path) else {
            throw AnnotationError.invalidData
        }
        return url
    }

    func delete(path: String) async throws {
        try validate(path: path)
        if let url = files[path] { try FileManager.default.removeItem(at: url) }
        files[path] = nil
    }

    private func validate(_ annotation: Annotation, actorID: String) throws {
        guard actorID == participant.userId, annotation.authorId == actorID,
              annotation.roomId == participant.roomId else { throw AnnotationError.notOwner }
        guard annotation.isValid else { throw AnnotationError.invalidData }
    }

    private func validate(path: String) throws {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 4, parts[0] == "annotation-media",
              parts[1] == participant.roomId, parts[2] == participant.userId,
              parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }),
              parts[3].hasSuffix(".jpg") || parts[3].hasSuffix(".m4a") else {
            throw AnnotationError.invalidData
        }
    }

    private func store(_ annotation: Annotation) {
        var values = documents.value
        values[annotation.id] = annotation
        documents.send(values)
    }
}
#endif

#Preview("세로", traits: .portrait) {
    NavigationStack {
        ReadingView(
            book: .mock,
            participant: Participant(roomId: "preview-room", userId: "preview-user", color: .color1)
        )
    }
}

#Preview("가로", traits: .landscapeLeft) {
    NavigationStack {
        ReadingView(
            book: .mock,
            participant: Participant(roomId: "preview-room", userId: "preview-user", color: .color1)
        )
    }
}
