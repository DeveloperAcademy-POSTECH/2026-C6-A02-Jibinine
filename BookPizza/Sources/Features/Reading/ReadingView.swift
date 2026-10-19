//
//  ReadingView.swift
//  BookPizza
//
//  Created by Jeongbin on 10/11/26.
//

import SwiftUI
import UIKit
import Combine

/// 독서 화면 전체를 조립한다. 본문 표시, 상단 도구, 페이지 입력, 첨부 화면을 연결한다.
/// 메모의 편집·저장은 annotations가, EPUB 파일 준비는 epubLoader가 담당한다.
struct ReadingView: View {
    let book: Book
    let documentURL: URL?
    @StateObject private var epubLoader = EPUBDocumentLoader()
    @StateObject private var annotations: ReadingAnnotationsViewModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @Environment(\.services) private var services
    @State private var windowSize: CGSize?
    // 이 화면에 들어온 '내 참여 정보'의 로컬 상태. currentPage는 1쪽부터 센다.
    // 페이지 이동 즉시 갱신하고, 뒤로갈 때 RoomService로 마지막 쪽수를 저장한다.
    @State private var participant: Participant
    // 입력 중에는 빈 문자열도 필요하므로 실제 쪽수와 별도로 보관한다.
    @State private var pageInput = ""
    @State private var pageErrorMessage = ""
    @State private var showsPageError = false
    @State private var isSavingProgress = false
    @State private var showsProgressSaveError = false
    @FocusState private var isPageInputFocused: Bool

    init(book: Book, participant: Participant, documentURL: URL? = nil) {
        self.book = book
        self.documentURL = documentURL ?? Bundle.main.url(forResource: "Sample", withExtension: "epub")
        _participant = State(initialValue: participant)
        _annotations = StateObject(wrappedValue: Self.makeAnnotations(bookID: book.id, participant: participant))
    }

    private static func makeAnnotations(bookID: String, participant: Participant) -> ReadingAnnotationsViewModel {
        // 빌드 설정이 아니라 실행 환경으로 구분한다. Xcode 프리뷰에서만 임시 저장소를 쓴다.
        if ReadingPreviewStore.isRunning {
            let store = ReadingPreviewStore(participant: participant)
            return ReadingAnnotationsViewModel(bookID: bookID, participant: participant,
                                               service: store, mediaService: store)
        }
        // 시뮬레이터를 포함한 일반 앱 실행은 실제 Firebase 서비스를 사용한다.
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
                updateCurrentPage(pageIndex + 1)
                annotations.finishEditing()
            }
        )
    }

    var body: some View {
        GeometryReader { geometry in
            // 키보드 때문에 줄어든 본문 높이가 아니라 창 크기로 한 쪽/두 쪽을 결정한다.
            let size = windowSize ?? geometry.size
            let displaysTwoPages = size.width > size.height

            VStack(spacing: 16) {
                readerContent(displaysTwoPages: displaysTwoPages)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // 쪽수 입력을 마칠 때만 동작한다. 메모의 텍스트 입력 터치를 가로채지 않는다.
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
            // 페이지나 화면 방향이 바뀌면, 현재 보이는 쪽의 메모 구독으로 교체한다.
            .task(id: annotationScope(displaysTwoPages: displaysTwoPages)) {
                annotations.observe(annotationScope(displaysTwoPages: displaysTwoPages))
            }
        }
        // 마지막 쪽수를 저장하는 동안 추가 터치로 페이지가 바뀌지 않게 한다.
        .allowsHitTesting(!isSavingProgress)
        .overlay {
            if isSavingProgress { ProgressView() }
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
        // 도구 버튼은 상태 변경만 요청하고, 편집 마무리와 저장은 ViewModel에서 처리한다.
        .toolbar {
            ReadingToolbar(
                title: book.title,
                pageStatus: pageCount > 0 ? "\(displayedPage)/\(pageCount)쪽" : "",
                availableWidth: windowSize?.width ?? 834,
                isReady: epubLoader.document != nil && !isSavingProgress,
                areAnnotationsVisible: annotations.areAnnotationsVisible,
                isTextToolSelected: annotations.tool == .text,
                isDrawToolSelected: annotations.tool == .draw,
                isEraseToolSelected: annotations.tool == .erase,
                isImageToolSelected: annotations.tool == .image,
                isAudioToolSelected: annotations.tool == .audio,
                onBack: saveProgressAndDismiss,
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
        // 다른 책 파일이 전달되었을 때만 EPUB 준비 작업을 새로 시작한다.
        .task(id: documentURL) {
            if let documentURL { await epubLoader.load(url: documentURL) }
        }
        .onChange(of: epubLoader.document?.id) { _, _ in
            if pageCount > 0 {
                updateCurrentPage(participant.currentPage)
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
        // 앱을 잠시 벗어나도 마지막 입력·펜 획을 놓치지 않도록 먼저 편집을 확정한다.
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { annotations.finishEditing(); annotations.stopAudio() }
        }
        .onDisappear { annotations.stopObserving() }
        // 다른 사람의 글이나 이미지는 편집 상자 대신 읽기 전용 상세 화면으로 연다.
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
        .alert("진도를 저장하지 못했어요", isPresented: $showsProgressSaveError) {
            Button("다시 시도") { saveProgressAndDismiss() }
            Button("취소", role: .cancel) {}
        }
    }

    /// 첨부를 시작할 때의 페이지·좌표를 유지한다. 선택 도중 다른 쪽으로 가도 위치가 섞이지 않는다.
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

    /// 방·책·판본과 현재 보이는 페이지 키를 묶어, 불러올 메모의 범위를 만든다.
    private func annotationScope(displaysTwoPages: Bool) -> AnnotationScope? {
        guard let document = epubLoader.document, document.pageCount > 0 else { return nil }
        let index = displayedPage - 1
        let first = displaysTwoPages ? index - index % 2 : index
        let end = min(first + (displaysTwoPages ? 2 : 1), document.pageCount)
        return AnnotationScope(roomId: participant.roomId, bookId: book.id, editionID: document.editionID,
                               pageKeys: (first..<end).map { document.annotationPageKey(at: $0) })
    }

    /// 준비 중 / 준비 완료 / 실패 상태에 따라 본문 영역을 교체한다.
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

    /// 하단 이전·다음 버튼과 쪽수 입력창. 이동 범위를 벗어나면 버튼을 비활성화한다.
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

    /// 평소에는 쪽수 범위를, 누르면 숫자 입력창을 표시한다. 유효한 숫자는 입력 즉시 반영한다.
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

                updateCurrentPage(page)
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

    /// 가로에서는 같은 펼침에 속하는 쪽을 '1–2', '3–4'처럼 표시한다.
    private func pageLabel(displaysTwoPages: Bool) -> String {
        guard displaysTwoPages, pageCount > 0 else {
            return String(displayedPage)
        }

        let first = displayedPage - (displayedPage - 1) % 2
        let last = first < pageCount ? first + 1 : first
        return first == last ? String(first) : "\(first)–\(last)"
    }

    /// 세로는 한 쪽, 가로는 펼침 시작 쪽을 기준으로 두 쪽씩 이동한다.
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
        updateCurrentPage(page)
        pageInput = String(page)
        isPageInputFocused = false
    }

    /// 입력을 마칠 때 범위를 확인하고, 비었거나 잘못된 쪽수이면 현재 쪽으로 되돌린다.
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
        updateCurrentPage(page)
        pageInput = String(page)
        isPageInputFocused = false
    }

    /// 손으로 넘기기·화살표·숫자 입력 모두 내 참여 정보의 같은 쪽수를 갱신한다.
    /// 가장 멀리 읽은 쪽수가 아니라 현재 위치이므로, 앞쪽으로 돌아가면 진도도 그 쪽으로 바뀐다.
    private func updateCurrentPage(_ page: Int) {
        guard pageCount > 0, !isSavingProgress else { return }
        participant.currentPage = min(max(page, 1), pageCount)
    }

    /// 마지막 쪽수를 저장한 뒤 화면을 닫는다. 실패하면 리더에 머물러 재시도할 수 있다.
    private func saveProgressAndDismiss() {
        guard !isSavingProgress else { return }
        isPageInputFocused = false
        annotations.finishEditing()
        annotations.stopAudio()

        // 책이 아직 준비되지 않았으면 기존 진도를 0쪽으로 덮어쓰지 않는다.
        // 프리뷰는 실제 참여자 문서를 수정하지 않고 화면만 닫는다.
        guard pageCount > 0, !ReadingPreviewStore.isRunning else {
            dismiss()
            return
        }

        let page = displayedPage
        let roomId = participant.roomId
        let userId = participant.userId
        let roomService = services.room
        isSavingProgress = true
        showsProgressSaveError = false

        Task { @MainActor in
            do {
                try await roomService.updateCurrentPage(roomId: roomId, userId: userId, page: page)
                isSavingProgress = false
                dismiss()
            } catch {
                isSavingProgress = false
                showsProgressSaveError = true
            }
        }
    }
}

/// Xcode 프리뷰에서만 사용하는 메모·첨부 저장소. 실제 앱에서는 Firebase 구현을 주입한다.
/// 메모는 메모리에, 첨부는 임시 폴더에 보관하므로 앱의 영구 저장소가 아니다.
@MainActor
private final class ReadingPreviewStore: AnnotationService, AnnotationMediaService {
    static var isRunning: Bool {
        ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
    }

    private let participant: Participant
    // 값이 바뀔 때마다 구독자에게 알려 프리뷰에서도 작성·수정 결과가 바로 표시되게 한다.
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

    // 선택·녹음 화면이 원본 임시 파일을 정리해도 첨부가 남도록 별도 사본을 보관한다.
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
