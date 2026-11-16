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
    static let openingStatusMessage = "책을 불러오고 있어요."

    let book: Book
    let documentURL: URL?
    private let onInitialLoadingFinished: () -> Void
    private let onReadingCompleted: (() -> Void)?
    private let focusesSavedPageBody: Bool
    @ObservedObject private var epubLoader: EPUBDocumentLoader
    @StateObject private var annotations: ReadingAnnotationsViewModel
    @StateObject private var discussions: ReadingDiscussionsViewModel
    @StateObject private var readingPresence = ReadingPresenceViewModel(service: FirestoreReadingPresenceService())
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverEnabled
    @Environment(\.dismiss) private var dismiss
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.services) private var services
    @Environment(\.isDuoDevice) private var isDuoDevice
    @Environment(\.isDuoFolded) private var isDuoFolded
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var windowSize: CGSize?
    @State private var isDiscussionSheetActive = false
    @State private var isPenWidthPresented = false
    @State private var isTextSizePresented = false
    @State private var isReaderVisible = false
    @State private var isPageCurling = false
    @State private var hasFinishedInitialBodyFocus = false
    @State private var selectedActiveReaderID: String?
    @State private var presencePopoverSize = CGSize(width: 200, height: 66)
    @State private var lastReaderControlInteractionAt = Date.distantPast
    @State private var pendingHistoryAction: Task<Void, Never>?
    /// 아이폰 소감 페이지에서 다음으로 버튼을 쪽 이동 컨트롤 바로 위에 두기 위한 컨트롤 높이
    @State private var pageControlsHeight: CGFloat = 0
    // 이 화면에 들어온 '내 참여 정보'의 로컬 상태. currentPage는 1쪽부터 센다.
    // 페이지 이동 즉시 갱신하고, 뒤로갈 때 전체 쪽수와 마지막 읽은 위치를 저장한다.
    @State private var participant: Participant
    @State private var room: Room?
    // 입력 중에는 빈 문자열도 필요하므로 실제 쪽수와 별도로 보관한다.
    @State private var pageInput = ""
    @State private var pageErrorMessage = ""
    @State private var showsPageError = false
    @State private var showsCompletionConfirmation = false
    @State private var requestsCompletion = false
    @State private var progressViewModel = ReadingProgressViewModel()
    @State private var discussionKeyboardOverlap: CGFloat = 0
    @FocusState private var isPageInputFocused: Bool
    @AccessibilityFocusState(for: .voiceOver) private var isDocumentErrorFocused: Bool
    @AccessibilityFocusState(for: .voiceOver) private var isNextPageButtonFocused: Bool
    /// 대화의 장 전체보기에서 들어왔을 때 펼칠 쪽과 열 대화 (열고 나면 nil)
    @State private var pendingDiscussion: ReadingDiscussionTarget?
    /// 음성 명령 "다음/이전 페이지"를 리더에 전달하는 연결 고리
    @State private var voicePageTurner = ReadingVoicePageTurner()

    init(
        book: Book,
        participant: Participant,
        epubLoader: EPUBDocumentLoader,
        room: Room? = nil,
        documentURL: URL? = nil,
        openingDiscussion: ReadingDiscussionTarget? = nil,
        onInitialLoadingFinished: @escaping () -> Void = {},
        onReadingCompleted: (() -> Void)? = nil
    ) {
        self.book = book
        self.epubLoader = epubLoader
        _pendingDiscussion = State(initialValue: openingDiscussion)
        self.documentURL = documentURL
        self.onInitialLoadingFinished = onInitialLoadingFinished
        self.onReadingCompleted = onReadingCompleted
        // 1쪽 진입은 기존 탐색 순서. 이후 쪽에서 이어 읽을 때만 본문을 시작점으로 삼는다.
        focusesSavedPageBody = participant.currentPage > 1 && openingDiscussion == nil
        _hasFinishedInitialBodyFocus = State(initialValue: !UIAccessibility.isVoiceOverRunning)
        _participant = State(initialValue: participant)
        let readingRoom = room.flatMap {
            $0.id == participant.roomId && $0.bookId == book.id ? $0 : nil
        }
        _room = State(initialValue: readingRoom)
        let discussionService: any ReadingDiscussionService = ReadingPreviewStore.isRunning
            ? ReadingDiscussionPreviewStore(participant: participant) : FirestoreDiscussionService()
        let discussions = ReadingDiscussionsViewModel(bookID: book.id, participant: participant, service: discussionService)
        _discussions = StateObject(wrappedValue: discussions)
        _annotations = StateObject(wrappedValue: Self.makeAnnotations(bookID: book.id, participant: participant,
                                                                     discussions: discussions, roomMode: readingRoom?.mode))
    }

    private static func makeAnnotations(bookID: String, participant: Participant,
                                        discussions: ReadingDiscussionsViewModel, roomMode: RoomMode?) -> ReadingAnnotationsViewModel {
        // 빌드 설정이 아니라 실행 환경으로 구분한다. Xcode 프리뷰에서만 임시 저장소를 쓴다.
        if ReadingPreviewStore.isRunning {
            let store = ReadingPreviewStore(participant: participant)
            return ReadingAnnotationsViewModel(bookID: bookID, participant: participant,
                                               service: store, mediaService: store, discussions: discussions,
                                               penSettings: ReadingPenSettings(defaults: nil), roomMode: roomMode ?? .basic)
        }
        // 시뮬레이터를 포함한 일반 앱 실행은 실제 Firebase 서비스를 사용한다.
        return ReadingAnnotationsViewModel(
            bookID: bookID, participant: participant,
            service: FirestoreAnnotationService(),
            mediaService: FirebaseAnnotationMediaService(userID: participant.userId), discussions: discussions,
            roomMode: roomMode
        )
    }

    // 종이책 쪽수가 아닌 실제 EPUB 고정 레이아웃의 측정값.
    private var pageCount: Int { epubLoader.document?.pageCount ?? 0 }

    private var awaitsInitialBodyFocus: Bool {
        focusesSavedPageBody && isVoiceOverEnabled && !hasFinishedInitialBodyFocus && epubLoader.errorMessage == nil
    }

    // 카드·시트가 열린 동안에는 책 본문과 뒤쪽 도구를 VoiceOver 탐색에서 제외한다.
    private var isDiscussionPresented: Bool {
        annotations.areAnnotationsVisible && discussions.selectedDiscussion != nil
    }

    private var isSavingProgress: Bool { progressViewModel.isSaving }
    private var usesCompactLayout: Bool { windowLayout.usesCompactLayout }
    // 좁은 창에서 연 시트는 창을 다시 넓혀도 닫지 않아 댓글 초안을 유지한다.
    private var usesDiscussionSheet: Bool { usesCompactLayout || isDiscussionSheetActive }
    private var usesTwoPageLayout: Bool { displaysTwoPages(in: windowSize ?? .zero) }
    private var usesTrailingTools: Bool { AppLayout.isPhone && isDuoDevice }

    private func displaysTwoPages(in size: CGSize) -> Bool {
        ReadingPageDisplayPolicy.displaysTwoPages(
            in: CGSize(width: min(size.width, windowLayout.width), height: size.height), isExpandedDuo: isDuoDevice && !isDuoFolded
        )
    }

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
        readerWithLifecycle
        .background {
            ReadingCompletionAlertPresenter(isPresented: $showsCompletionConfirmation) {
                requestsCompletion = true
            }
        }
        .readingCompletion(
            isRequested: $requestsCompletion, book: book, participant: $participant,
            totalPageCount: pageCount, services: services, onFinished: {
                if let onReadingCompleted { onReadingCompleted() }
                else { dismiss() }
            }
        )
        // 다른 사람의 글이나 이미지는 편집 상자 대신 읽기 전용 상세 화면으로 연다.
        .sheet(item: Binding(
            get: { annotations.inspectedAnnotation },
            set: { _ in annotations.dismissInspection() }
        )) { note in
            annotationDetail(note)
        }
        .sheet(item: Binding(
            get: { annotations.attachmentPlacement },
            set: { _ in annotations.dismissAttachmentPlacement() }
        )) { placement in
            attachmentComposer(for: placement)
        }
        .sheet(item: Binding(
            // 작성 중에는 창 크기가 바뀌어도 시트를 띄운 위치를 옮기지 않는다.
            get: { isDiscussionSheetActive && discussions.selectedDiscussion != nil ? nil : discussions.composer },
            set: { if $0 == nil { discussions.cancelComposing() } }
        )) { composer in
            discussionComposerSheet(for: composer)
        }
        .sheet(isPresented: Binding(
            get: { usesDiscussionSheet && annotations.areAnnotationsVisible && discussions.selectedDiscussion != nil
                && (discussions.composer == nil || isDiscussionSheetActive) },
            set: { if !$0 { isDiscussionSheetActive = false; discussions.close() } }
        )) {
            if let discussion = discussions.selectedDiscussion {
                ReadingDiscussionCardView(model: discussions, discussion: discussion)
                    .id(discussion.id)
                    .onAppear { isDiscussionSheetActive = true }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.surfaceCanvas)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
                    .sheet(item: Binding(
                        get: { discussions.composer },
                        set: { if $0 == nil { discussions.cancelComposing() } }
                    )) { composer in
                        discussionComposerSheet(for: composer)
                    }
                    .alert("대화를 처리하지 못했어요", isPresented: Binding(
                        get: { discussions.errorMessage != nil && discussions.composer == nil },
                        set: { if !$0 { discussions.clearError() } }
                    )) {
                        if discussions.failedDeletion != nil {
                            Button("다시 시도") { Task { await discussions.retryDeletion() } }
                        }
                        Button("확인", role: .cancel) { discussions.clearError() }
                    } message: { Text(discussions.errorMessage ?? "") }
            }
        }
        .alert("페이지를 확인해 주세요", isPresented: $showsPageError) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(pageErrorMessage)
        }
        .alert("진도를 저장하지 못했어요", isPresented: Binding(
            get: { progressViewModel.errorMessage != nil },
            set: { if !$0 { progressViewModel.dismissError() } }
        )) {
            Button("다시 시도") { saveProgressAndDismiss() }
            Button("취소", role: .cancel) {}
        } message: {
            Text(progressViewModel.errorMessage ?? "")
        }
        .alert("대화를 처리하지 못했어요", isPresented: Binding(
            get: { discussions.errorMessage != nil && discussions.composer == nil
                && (!usesDiscussionSheet || discussions.selectedDiscussion == nil) },
            set: { if !$0 { discussions.clearError() } }
        )) {
            if discussions.failedDeletion != nil {
                Button("다시 시도") { Task { await discussions.retryDeletion() } }
            }
            Button("확인", role: .cancel) { discussions.clearError() }
        } message: { Text(discussions.errorMessage ?? "") }
    }

    private func discussionComposerSheet(for composer: ReadingDiscussionComposer) -> some View {
        // 같은 작성 화면의 크기만 바꿔 제목·본문·투표 초안과 포커스를 유지한다.
        ReadingDiscussionComposerView(model: discussions, composer: composer)
            .frame(idealWidth: usesCompactLayout ? nil : min(max((windowSize?.width ?? 834) - 64, 320), 1100),
                   idealHeight: usesCompactLayout ? nil : max((windowSize?.height ?? 834) - 32, 400))
            .presentationSizing(ReadingDiscussionComposerSizing(isCompact: usesCompactLayout))
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
    }

    // 본문·툴바·시트의 타입 검사를 나눠 긴 body 전체를 한 번에 추론하지 않게 한다.
    private var readerWithDocumentLifecycle: some View {
        readerWithToolbar
        // 별도 파일을 넘기지 않으면 선택한 책의 Storage EPUB을 준비한다.
        .task(id: [book.id, book.epubStoragePath, documentURL?.absoluteString]) {
            await epubLoader.load(book: book, service: services.bookDocument, documentURL: documentURL)
        }
        .task(id: participant.roomId) { await loadRoomIfNeeded() }
        .task(id: activePresenceScope) {
            if let scope = activePresenceScope {
                readingPresence.start(scope: scope, userID: participant.userId, page: displayedPage)
            } else {
                readingPresence.stop()
                selectedActiveReaderID = nil
            }
        }
        .onChange(of: epubLoader.document?.id) { _, _ in
            isPenWidthPresented = false
            isPageCurling = false
            if pageCount > 0 {
                // 열 대화가 있으면 그 대화의 쪽부터, 아니면 마지막으로 읽던 쪽부터
                updateCurrentPage(pendingDiscussion?.page ?? participant.currentPage)
            }
        }
        // 그 쪽의 대화와 참여자 정보를 받아온 뒤에 대화를 연다 (둘 다 실시간 구독이라 도착 순서가 정해져 있지 않음)
        .onChange(of: discussions.discussions) { _, _ in openPendingDiscussionIfReady() }
        .onChange(of: discussions.members) { _, members in
            openPendingDiscussionIfReady()
            // 다시 입장했을 때도 이 방의 내 완독 상태만 반영한다. 읽는 중인 쪽수는 유지한다.
            if let me = members[participant.userId]?.participant,
               me.roomId == participant.roomId, let finishedAt = me.finishedAt {
                participant.finishedAt = finishedAt
            }
        }
        .onAppear {
            isReaderVisible = true
            pageInput = String(displayedPage)
        }
    }

    private var readerWithLifecycle: some View {
        readerWithDocumentLifecycle
        .onChange(of: discussions.selectedID) { _, selectedID in
            if selectedID == nil { isDiscussionSheetActive = false }
            else if let selected = discussions.selectedDiscussion { updateCurrentPage(selected.page) }
        }
        .onChange(of: discussions.composer?.id) { _, _ in
            // 오른쪽 쪽에서 작성하던 대화도 한 쪽 배치로 바뀌면 같은 쪽을 유지한다.
            if let composer = discussions.composer { updateCurrentPage(composer.discussion.page) }
        }
        .onChange(of: usesTwoPageLayout) { _, showsTwoPages in
            isPageCurling = false
            annotations.finishEditing()
            isPenWidthPresented = false
            isTextSizePresented = false
            if !showsTwoPages, let selected = discussions.selectedDiscussion {
                updateCurrentPage(selected.page)
            }
        }
        .onChange(of: displayedPage) { _, page in
            readingPresence.updatePage(page)
            annotations.finishEditing()
            if !isPageInputFocused {
                pageInput = String(page)
            }
        }
        .onChange(of: isPageInputFocused) { _, _ in
            pageInput = String(displayedPage)
        }
        .onChange(of: annotations.tool == .draw) { _, isDrawing in
            if !isDrawing { isPenWidthPresented = false }
        }
        .onChange(of: annotations.tool == .text) { _, isText in
            if !isText { isTextSizePresented = false }
        }
        .onChange(of: annotations.areAnnotationsVisible) { _, isVisible in
            if !isVisible { isPenWidthPresented = false; isTextSizePresented = false }
        }
        .onChange(of: activeReaders.map(\.id)) { _, ids in
            if let selectedActiveReaderID, !ids.contains(selectedActiveReaderID) {
                self.selectedActiveReaderID = nil
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in
            if isPageInputFocused { isPageInputFocused = false }
        }
        // 앱을 잠시 벗어나도 마지막 입력·펜 획을 놓치지 않도록 먼저 편집을 확정한다.
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                readingPresence.stop()
                selectedActiveReaderID = nil
                isPenWidthPresented = false
                isTextSizePresented = false
                annotations.finishEditing()
                annotations.stopAudio()
            }
        }
        .onDisappear {
            pendingHistoryAction?.cancel()
            isReaderVisible = false
            isPageCurling = false
            readingPresence.stop()
            selectedActiveReaderID = nil
            isPenWidthPresented = false
            isTextSizePresented = false
            annotations.stopObserving()
            discussions.stopObserving()
        }
    }

    private var readerWithToolbar: some View {
        GeometryReader { geometry in
            let hasSideStatusArea = usesTrailingTools && geometry.safeAreaInsets.trailing >= 72
            let size = windowSize ?? geometry.size
            // 펼친 Duo의 세로 상태 표시줄은 오른쪽에만 있으므로, 왼쪽 상단 공간을 헤더로 활용한다.
            // 헤더가 들어갈 높이가 없는 일반 안전 영역은 그대로 유지한다.
            let usesTopStatusArea = usesTrailingTools && !isDuoFolded
                && size.height > size.width && geometry.safeAreaInsets.top >= 68
            let toolsWidth = hasSideStatusArea ? geometry.safeAreaInsets.trailing : 80
            // iPad는 다른 화면의 상단 줄과 같은 높이 (ReadingHeaderMetrics)
            let headerTopPadding = usesTopStatusArea
                ? max(12, (geometry.safeAreaInsets.top - 56) / 2)
                : (AppLayout.isPhone ? (usesTrailingTools ? 24 : 6) : ReadingHeaderMetrics.topPadding)
            let ignoredEdges = (hasSideStatusArea ? Edge.Set.trailing : [])
                .union(usesTopStatusArea ? .top : [])
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    readerToolbar(layout: usesTrailingTools ? .headerOnly : .top)
                        // 오른쪽 도구 열을 포함해 상태 아이콘용 너비를 확보한다.
                        .padding(.trailing, usesTopStatusArea ? max(0, 144 - toolsWidth) : 0)
                        .padding(.top, headerTopPadding)
                        .padding(.bottom, 6)
                        .accessibilityElement(children: .contain)
                        .accessibilityHidden(awaitsInitialBodyFocus || isDiscussionPresented)
                    // 시스템 내비게이션 바와 분리하지 않고, 접히는 종이가 툴바 위에도 그려지게 한다.
                    readerCanvas
                        .zIndex(1)
                        // VoiceOver의 기본 시작점과 탐색 순서도 본문이 먼저다.
                        // 초점 이동 요청이 늦게 처리돼도 뒤로가기·책 정보부터 읽지 않게 한다.
                        .accessibilityElement(children: .contain)
                        .accessibilitySortPriority(focusesSavedPageBody ? 1 : 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .zIndex(1)
                .accessibilityElement(children: .contain)
                .accessibilitySortPriority(focusesSavedPageBody ? 1 : 0)

                if usesTrailingTools {
                    readerToolbar(layout: .trailing)
                        .accessibilityHidden(awaitsInitialBodyFocus || isDiscussionPresented)
                        .padding(.vertical, 8)
                        .frame(maxHeight: .infinity)
                        // Duo의 오른쪽 시계·상태 아이콘 아래에 도구를 배치한다.
                        .padding(.top, hasSideStatusArea ? (isDuoFolded ? 160 : 144) : 0)
                        .frame(width: toolsWidth)
                }
            }
            // 세로에서는 헤더가 상단 여백을, 가로에서는 도구 열이 오른쪽 여백을 활용한다.
            .ignoresSafeArea(.container, edges: ignoredEdges)
        }
        // 전체 독서 화면 안에 겹쳐야 툴바 아래에서도 슬라이더 터치를 받을 수 있고 본문 높이도 유지된다.
        .overlayPreferenceValue(ReadingPenWidthAnchorKey.self) { anchor in
            penWidthControl(at: anchor)
                .accessibilityHidden(isDiscussionPresented)
        }
        .overlayPreferenceValue(ReadingTextSizeAnchorKey.self) { anchor in
            textSizeControl(at: anchor)
                .accessibilityHidden(isDiscussionPresented)
        }
        .overlayPreferenceValue(ReadingPresenceAnchorKey.self) { anchors in
            activeReaderPopover(anchors: anchors)
                .accessibilityHidden(isDiscussionPresented)
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .navigationBar)
        .voicePageTurner(voicePageTurner)
    }

    private func readerToolbar(layout: ReadingToolbar.Layout) -> some View {
        ReadingToolbar(
            title: book.title,
            roomMode: annotations.roomMode,
            currentPageLabel: pageLabel(displaysTwoPages: displaysTwoPages(in: windowSize ?? .zero)),
            totalPageCount: pageCount,
            isReady: annotations.roomMode != nil && epubLoader.document != nil && !isSavingProgress,
            areAnnotationsVisible: annotations.areAnnotationsVisible,
            isTextToolSelected: annotations.tool == .text,
            isDrawToolSelected: annotations.tool == .draw,
            isEraseToolSelected: annotations.tool == .erase,
            isImageToolSelected: annotations.tool == .image,
            isAudioToolSelected: annotations.tool == .audio,
            isDiscussionToolSelected: annotations.tool == .discussion,
            onBack: saveProgressAndDismiss,
            onText: {
                registerReaderControlInteraction()
                isPageInputFocused = false
                isPenWidthPresented = false
                if annotations.tool == .text {
                    isTextSizePresented.toggle()
                } else {
                    isTextSizePresented = false
                    annotations.setTool(.text)
                }
            },
            onDraw: {
                registerReaderControlInteraction()
                isPageInputFocused = false
                isTextSizePresented = false
                if annotations.tool == .draw {
                    isPenWidthPresented.toggle()
                } else {
                    isPenWidthPresented = false
                    annotations.setTool(.draw)
                }
            },
            onErase: {
                registerReaderControlInteraction()
                isPageInputFocused = false
                annotations.setTool(.erase)
            },
            onImage: {
                registerReaderControlInteraction()
                isPageInputFocused = false
                annotations.setTool(.image)
            },
            onAudio: {
                registerReaderControlInteraction()
                isPageInputFocused = false
                annotations.setTool(.audio)
            },
            onDiscussion: {
                registerReaderControlInteraction()
                isPageInputFocused = false
                annotations.setTool(.discussion)
            },
            onToggleAnnotations: {
                registerReaderControlInteraction()
                isPageInputFocused = false
                annotations.toggleAnnotationsVisibility()
            },
            activeReaders: activeReaders,
            selectedActiveReaderID: selectedActiveReaderID,
            onSelectActiveReader: { id in
                registerReaderControlInteraction()
                isPenWidthPresented = false
                isTextSizePresented = false
                selectedActiveReaderID = selectedActiveReaderID == id ? nil : id
            },
            layout: layout,
            canUndo: annotations.canUndo && !isSavingProgress,
            canRedo: annotations.canRedo && !isSavingProgress,
            onUndo: { requestHistoryAction(undoing: true) },
            onRedo: { requestHistoryAction(undoing: false) }
        )
        // 본문 위에 떠 있는 바라서 글자 크기 상한을 둔다 (자세한 이유는 ReadingToolbar.maximumDynamicTypeSize)
        .dynamicTypeSize(...ReadingToolbar.maximumDynamicTypeSize)
    }

    /// 하단 쪽수 이동 컨트롤의 글자 크기 상한
    /// - 본문 위에 떠 있어서 접근성 크기 끝까지 키우면 본문을 가린다 → AX2까지만 키운다
    private static let pageControlsMaximumDynamicTypeSize: DynamicTypeSize = .accessibility2

    /// 하단 쪽수 이동 컨트롤 배율 (위 상한을 적용한 글자 크기 기준. 기본 1)
    private var pageControlsScale: CGFloat {
        min(dynamicTypeSize, Self.pageControlsMaximumDynamicTypeSize).bodyScale
    }

    @ViewBuilder
    private func penWidthControl(at anchor: Anchor<CGRect>?) -> some View {
        if isPenWidthPresented, annotations.tool == .draw, annotations.areAnnotationsVisible,
           epubLoader.document != nil, !isSavingProgress, let anchor {
            GeometryReader { geometry in
                let horizontalInset: CGFloat = 16
                let width = min(ReadingPenWidthControl.preferredWidth, max(geometry.size.width - horizontalInset * 2, 0))
                let buttonFrame = geometry[anchor]
                if width > 0 {
                    ReadingPenWidthControl(
                        width: Binding(get: { annotations.penWidth }, set: annotations.setPenWidth),
                        color: Color(annotations.color.annotationUIColor)
                    )
                    .frame(width: width)
                    .position(toolControlPosition(button: buttonFrame, width: width,
                                                  height: ReadingPenWidthControl.height, in: geometry.size))
                }
            }
        }
    }

    @ViewBuilder
    private func textSizeControl(at anchor: Anchor<CGRect>?) -> some View {
        if isTextSizePresented, annotations.tool == .text, annotations.areAnnotationsVisible,
           epubLoader.document != nil, !isSavingProgress, let anchor {
            GeometryReader { geometry in
                let horizontalInset: CGFloat = 16
                let width = min(ReadingTextSizeControl.preferredWidth, max(geometry.size.width - horizontalInset * 2, 0))
                let buttonFrame = geometry[anchor]
                if width > 0 {
                    ReadingTextSizeControl(
                        size: Binding(get: { annotations.textFontSize }, set: annotations.setTextFontSize),
                        color: Color(annotations.color.annotationUIColor)
                    )
                    .frame(width: width)
                    .position(toolControlPosition(button: buttonFrame, width: width,
                                                  height: ReadingTextSizeControl.height, in: geometry.size))
                }
            }
        }
    }

    /// 오른쪽 도구의 설정 패널은 버튼 왼쪽에 열어 막대와 화면 아래로 넘치지 않게 한다.
    private func toolControlPosition(button: CGRect, width: CGFloat, height: CGFloat, in size: CGSize) -> CGPoint {
        let x = usesTrailingTools ? button.minX - 8 - width / 2 : button.midX
        let y = usesTrailingTools ? button.midY : button.maxY + 8 + height / 2
        return CGPoint(
            x: min(max(x, 16 + width / 2), size.width - 16 - width / 2),
            y: usesTrailingTools ? min(max(y, 8 + height / 2), size.height - 8 - height / 2) : y
        )
    }

    private var activePresenceScope: ReadingPresenceScope? {
        guard isReaderVisible, scenePhase == .active, !ReadingPreviewStore.isRunning,
              let document = epubLoader.document, let room,
              room.id == participant.roomId, room.bookId == book.id, document.pageCount > 0 else { return nil }
        return ReadingPresenceScope(roomID: room.id, bookID: book.id, editionID: document.editionID,
                                    pageCount: document.pageCount)
    }

    private var activeReaders: [ReadingActiveReader] {
        readingPresence.activeReaders.compactMap { presence in
            guard presence.userId != participant.userId,
                  let member = discussions.members[presence.userId],
                  member.participant.roomId == participant.roomId,
                  let character = RoomCardCharacter(participantColor: member.participant.color) else { return nil }
            let nickname = member.user?.nickname.trimmingCharacters(in: .whitespacesAndNewlines)
            return ReadingActiveReader(id: presence.userId,
                                       nickname: nickname.flatMap { $0.isEmpty ? nil : $0 } ?? character.nickname,
                                       color: member.participant.color, currentPage: presence.currentPage)
        }
    }

    @ViewBuilder
    private func activeReaderPopover(anchors: [String: Anchor<CGRect>]) -> some View {
        if let id = selectedActiveReaderID, let anchor = anchors[id],
           let reader = activeReaders.first(where: { $0.id == id }) {
            GeometryReader { geometry in
                let button = geometry[anchor]
                let center = min(max(button.midX, 16 + presencePopoverSize.width / 2),
                                 geometry.size.width - 16 - presencePopoverSize.width / 2)
                ZStack(alignment: .topLeading) {
                    Color.clear.contentShape(Rectangle()).onTapGesture { selectedActiveReaderID = nil }
                    ReadingPresencePopover(reader: reader, pointerOffset: button.midX - center) {
                        guard (1...pageCount).contains(reader.currentPage) else { return }
                        prepareForPageNavigation()
                        annotations.stopAudio()
                        updateCurrentPage(reader.currentPage)
                        pageInput = String(reader.currentPage)
                        isPageInputFocused = false
                        selectedActiveReaderID = nil
                    }
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { presencePopoverSize = $0 }
                    .position(x: center, y: button.maxY + 6 + presencePopoverSize.height / 2)
                }
            }
        }
    }

    /// 방을 전달받지 않은 기존 호출도 유지한다. 내 참여 정보의 roomId로 실제 방 이름을 조회한다.
    private func loadRoomIfNeeded() async {
        if let room {
            annotations.setRoomMode(room.mode)
            return
        }
        guard !ReadingPreviewStore.isRunning else { return }
        guard let value = try? await services.room.fetchRoom(id: participant.roomId),
              !Task.isCancelled, value.id == participant.roomId, value.bookId == book.id else { return }
        room = value
        annotations.setRoomMode(value.mode)
    }

    private var readerCanvas: some View {
        GeometryReader { geometry in
            // 키보드 때문에 줄어든 본문 높이가 아니라 창 크기로 한 쪽/두 쪽을 결정한다.
            let size = windowSize ?? geometry.size
            let displaysTwoPages = self.displaysTwoPages(in: size)

            ZStack(alignment: .topTrailing) {
                VStack(spacing: 16) {
                    readerContent(displaysTwoPages: displaysTwoPages)
                        .frame(width: geometry.size.width)
                        .frame(maxHeight: .infinity)
                        // 종이가 아래 여백으로 접힐 때 뒤에 놓인 흰 영역에 덮이지 않게 한다.
                        .zIndex(1)
                        // 본문 안에서도 상단의 실행 취소 버튼이나 하단 쪽수보다 글을 먼저 탐색한다.
                        .accessibilityElement(children: .contain)
                        .accessibilitySortPriority(focusesSavedPageBody ? 1 : 0)
                        // 쪽수 입력을 마칠 때만 동작한다. 메모의 텍스트 입력 터치를 가로채지 않는다.
                        .simultaneousGesture(TapGesture().onEnded {
                            if isPageInputFocused { isPageInputFocused = false }
                        }, isEnabled: isPageInputFocused)

                    if pageCount > 0 {
                        Group {
                            if isReflectionVisible(displaysTwoPages: displaysTwoPages), !participant.isFinished {
                                ReadingReflectionControls(pagesOnTrailingEdge: usesTrailingTools,
                                                          onNext: requestReadingCompletion) {
                                    pageControls(displaysTwoPages: displaysTwoPages)
                                }
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { pageControlsHeight = $0 }
                                .padding(.bottom, 12)
                                .accessibilityHidden(awaitsInitialBodyFocus || isDiscussionPresented)
                            } else {
                                pageControls(displaysTwoPages: displaysTwoPages)
                                    .frame(maxWidth: .infinity, alignment: usesTrailingTools ? .trailing : .center)
                                    .padding(.trailing, usesTrailingTools ? 12 : 0)
                                    .padding(.bottom, 12)
                            }
                        }
                        // 화면 전체는 키보드를 무시하므로, 쪽수 입력 중에만 쪽 이동 컨트롤을 키보드 위로 올려 입력칸이 보이게 한다.
                        // 본문 높이는 그대로 두고 컨트롤만 옮기며, 올라간 컨트롤이 본문 아래에 가려지지 않게 위 레이어로 올린다.
                        .offset(y: isPageInputFocused ? -discussionKeyboardOverlap : 0)
                        .zIndex(isPageInputFocused ? 2 : 0)
                        .reduceMotionAnimation(.easeOut(duration: 0.25), value: isPageInputFocused ? discussionKeyboardOverlap : 0)
                    }
                }
                // 하단 버튼의 최소 너비가 UIKit 본문·소감 캔버스까지 넓히지 않게 실제 영역을 고정한다.
                .frame(width: geometry.size.width, height: geometry.size.height)
                // 아이폰 소감 페이지: 본문 높이를 줄이지 않도록 다음으로 버튼을 본문 위 레이어에 올린다.
                .overlay(alignment: usesTrailingTools ? .bottomTrailing : .bottom) {
                    // 쪽수 입력 중에는 쪽 이동 컨트롤이 키보드 위로 올라가므로 겹치지 않게 잠시 숨긴다.
                    if AppLayout.isPhone, pageCount > 0, !participant.isFinished, !isPageInputFocused,
                       isReflectionVisible(displaysTwoPages: displaysTwoPages) {
                        ReadingReflectionNextButton(action: requestReadingCompletion)
                            .padding(.horizontal, windowLayout.horizontalPadding)
                            .padding(.bottom, pageControlsHeight + 12 + 12)
                            .accessibilityHidden(awaitsInitialBodyFocus || isDiscussionPresented)
                    }
                }
                // 오류 표시 여부도 본문 높이와 페이지 배율을 바꾸지 않게 별도 레이어로 올린다.
                .overlay(alignment: .top) {
                    annotationStatus.background(.background)
                        .accessibilityHidden(awaitsInitialBodyFocus || isDiscussionPresented)
                }
                // 페이지나 화면 방향이 바뀌면, 현재 보이는 쪽의 메모 구독으로 교체한다.
                .task(id: annotationScope(displaysTwoPages: displaysTwoPages)) {
                    let scope = annotationScope(displaysTwoPages: displaysTwoPages)
                    annotations.observe(scope)
                    discussions.observe(scope, pageNumbers: discussionPageNumbers(displaysTwoPages: displaysTwoPages))
                }
                // 카드 높이를 계산하는 본문과 같은 영역에서 키보드 겹침을 측정한다.
                .background {
                    ReadingDiscussionKeyboardObserver { discussionKeyboardOverlap = $0 }
                }
                .accessibilityHidden(isDiscussionPresented)
                if !usesTrailingTools, epubLoader.document != nil,
                   annotations.tool == .draw || annotations.tool == .erase {
                    ReadingHistoryControls(
                        canUndo: annotations.canUndo && !isSavingProgress,
                        canRedo: annotations.canRedo && !isSavingProgress,
                        onUndo: { requestHistoryAction(undoing: true) },
                        onRedo: { requestHistoryAction(undoing: false) }
                    )
                    .padding(.top, 6).padding(.trailing, 16)
                    // 넘김 중에는 종이 뒤로 보내고, 완료·취소 후 원래 레이어로 돌린다.
                    .zIndex(isPageCurling ? -1 : 1)
                    // 실시간 현황 말풍선과 종이 넘김이 실행 취소 버튼의 터치를 가로채지 않게 한다.
                    .allowsHitTesting(selectedActiveReaderID == nil && !isPageCurling)
                    .accessibilityHidden(isPageCurling || awaitsInitialBodyFocus || isDiscussionPresented)
                }
            }
            // 책 크기를 바꾸지 않고 별도 레이어에 카드만 올린다.
            .overlay(alignment: discussionAlignment(displaysTwoPages: displaysTwoPages)) {
                if !usesDiscussionSheet, annotations.areAnnotationsVisible, let discussion = discussions.selectedDiscussion {
                    ReadingDiscussionCardView(model: discussions, discussion: discussion,
                                              keyboardOverlap: discussionKeyboardOverlap)
                        .id(discussion.id)
                        .frame(width: min(450, max(geometry.size.width - windowLayout.horizontalPadding * 2, 0)),
                               // 위쪽 18pt·아래쪽 12pt 여백을 빼고 키보드 위 공간 안에 맞춘다.
                               height: max(0, min(695, geometry.size.height - discussionKeyboardOverlap - 30)))
                        .padding(.horizontal, windowLayout.horizontalPadding).padding(.top, 18)
                }
            }
        }
        // 마지막 쪽수를 저장하는 동안 추가 터치로 페이지가 바뀌지 않게 한다.
        .allowsHitTesting(!isSavingProgress)
        .overlay {
            if isSavingProgress {
                Color.clear
                    .frame(width: 112, height: 112)
                    .allowsHitTesting(false)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(voiceOver("reading.progress.saving", "독서 진도 저장 중"))
            }
        }
        .overlay(alignment: .top) {
            if let message = annotations.placementHintMessage {
                ReadingPlacementHintView(message: message, spokenMessage: placementAccessibilityHint)
                    .accessibilityHidden(isDiscussionPresented)
                    .padding(.horizontal, usesCompactLayout ? 16 : 0)
                    .padding(.top, 9)
            }
        }
        // 본문·메모의 캔버스 크기는 유지하고, 텍스트 입력의 키보드 회피는 리더 내부에서 위치만 보정한다.
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .background {
            ReadingWindowSizeObserver { windowSize = $0 }
        }
    }

    private func discussionPageNumbers(displaysTwoPages: Bool) -> [String: Int] {
        guard let document = epubLoader.document, document.pageCount > 0 else { return [:] }
        let range = document.pageSequence.visibleRange(containing: displayedPage, displaysTwoPages: displaysTwoPages)
        return Dictionary(uniqueKeysWithValues: range.map { (document.annotationPageKey(at: $0), $0 + 1) })
    }

    private func discussionAlignment(displaysTwoPages: Bool) -> Alignment {
        guard displaysTwoPages, let discussion = discussions.selectedDiscussion else { return .topTrailing }
        let firstPage = displayedPage - (displayedPage - 1) % 2
        return discussion.page == firstPage ? .topLeading : .topTrailing
    }

    private var placementAccessibilityHint: String {
        switch annotations.tool {
        case .discussion: voiceOver("reading.placement.discussion", "원하는 곳을 터치하여 대화의 장을 만드세요.")
        case .image: voiceOver("reading.placement.image", "원하는 곳을 터치하여 이미지를 첨부하세요.")
        case .audio: voiceOver("reading.placement.audio", "원하는 곳을 터치하여 음성 녹음을 하세요.")
        default: voiceOver("reading.placement.drawing", "필기·지우개 사용 중에는 화면 아래의 페이지 이동 버튼으로 넘겨주세요.")
        }
    }

    private func annotationDetail(_ note: Annotation) -> some View {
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
            .voiceOverNavigationTitle("메모", accessibilityTitle: voiceOver("reading.memo.title", "메모"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("닫기") { annotations.dismissInspection() }
                        .accessibilityLabel(voiceOver("creation.close", "닫기"))
                }
            }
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
                    .accessibilityLabel(annotations.errorResource.map { voiceOver($0) } ?? message)
                Spacer(minLength: 0)
                Button("재시도") { annotations.retry() }.font(.caption)
                    .frame(minHeight: 44)
                    .accessibilityLabel(voiceOver("room.list.loading.retry", "다시 시도"))
            }.padding(.horizontal)
        }
    }

    /// 방·책·판본과 현재 보이는 페이지 키를 묶어, 불러올 메모의 범위를 만든다.
    private func annotationScope(displaysTwoPages: Bool) -> AnnotationScope? {
        guard let document = epubLoader.document, document.pageCount > 0 else { return nil }
        let range = document.pageSequence.visibleRange(containing: displayedPage, displaysTwoPages: displaysTwoPages)
        return AnnotationScope(roomId: participant.roomId, bookId: book.id, editionID: document.editionID,
                               pageKeys: range.map { document.annotationPageKey(at: $0) })
    }

    /// 소감 페이지의 다음으로: 작성 중인 메모를 마무리하고 완독 확인을 띄운다.
    private func requestReadingCompletion() {
        isPageInputFocused = false
        annotations.finishEditing()
        annotations.stopAudio()
        showsCompletionConfirmation = true
    }

    private func isReflectionVisible(displaysTwoPages: Bool) -> Bool {
        guard let document = epubLoader.document else { return false }
        return document.pageSequence.visibleRange(containing: displayedPage, displaysTwoPages: displaysTwoPages)
            .contains(document.pageSequence.reflectionPageIndex)
    }

    /// 준비 중 / 준비 완료 / 실패 상태에 따라 본문 영역을 교체한다.
    @ViewBuilder
    private func readerContent(displaysTwoPages: Bool) -> some View {
        if let document = epubLoader.document {
            EPUBReaderView(
                document: document,
                currentPageIndex: pageIndexBinding,
                annotations: annotations,
                displaysTwoPages: displaysTwoPages,
                animatesPageChanges: !isPageInputFocused,
                focusesReadingStart: focusesSavedPageBody,
                isReadingAccessibilityEnabled: !isDiscussionPresented,
                voicePageTurner: voicePageTurner,
                onCurlStateChange: { isPageCurling = $0 },
                onVoiceOverPageEnd: { isNextPageButtonFocused = true },
                onReadingStartFinished: { hasFinishedInitialBodyFocus = true },
                onInitialLoadingFinished: onInitialLoadingFinished
            )
            .id("\(document.id)-\(displaysTwoPages)")
        } else if let message = epubLoader.errorMessage {
            ContentUnavailableView {
                Label("책을 열지 못했어요", systemImage: "book.closed")
                    .accessibilityLabel(voiceOver("reading.document.openFailed", "책을 열지 못했어요"))
                    .accessibilityFocused($isDocumentErrorFocused)
                    .task { isDocumentErrorFocused = true }
            } description: {
                Text(message)
                    .accessibilityLabel(epubLoader.errorResource.map { voiceOver($0) } ?? message)
            } actions: {
                Button("다시 시도") {
                    Task {
                        await epubLoader.load(book: book, service: services.bookDocument,
                                              documentURL: documentURL, force: true)
                    }
                }
                .accessibilityLabel(voiceOver("room.list.loading.retry", "다시 시도"))
            }
        } else {
            ZStack {
                if !epubLoader.preparationControllers.isEmpty {
                    EPUBPreparationViews(controllers: epubLoader.preparationControllers)
                        .accessibilityHidden(true)
                }
                Rectangle().fill(.background)
                // 로딩 안내는 ReadingDestinationView의 단일 화면에서 표시한다.
            }
        }
    }

    /// 하단 이전·다음 버튼과 쪽수 입력창. 이동 범위를 벗어나면 버튼을 비활성화한다.
    private func pageControls(displaysTwoPages: Bool) -> some View {
        HStack(spacing: 4) {
            Button {
                movePage(by: -1, displaysTwoPages: displaysTwoPages)
            } label: {
                Image(systemName: "chevron.left")
                    .frame(width: 44 * pageControlsScale, height: 44 * pageControlsScale)
                    .contentShape(Rectangle())
            }
            .disabled(adjacentPage(by: -1, displaysTwoPages: displaysTwoPages) == nil)
            .accessibilityLabel(voiceOver("reading.pages.previous", "이전 페이지 넘기기"))

            pageNumberControl(displaysTwoPages: displaysTwoPages)

            Button {
                movePage(by: 1, displaysTwoPages: displaysTwoPages)
            } label: {
                Image(systemName: "chevron.right")
                    .frame(width: 44 * pageControlsScale, height: 44 * pageControlsScale)
                    .contentShape(Rectangle())
            }
            .disabled(adjacentPage(by: 1, displaysTwoPages: displaysTwoPages) == nil)
            .accessibilityLabel(voiceOver("reading.pages.next", "다음 페이지 넘기기"))
            .accessibilityFocused($isNextPageButtonFocused)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color(red: 0.60, green: 0.39, blue: 0.26))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Color(red: 0.90, green: 0.86, blue: 0.82),
            in: Capsule()
        )
        .accessibilityHidden(awaitsInitialBodyFocus || isDiscussionPresented)
        .dynamicTypeSize(...Self.pageControlsMaximumDynamicTypeSize)
    }

    /// 평소에는 쪽수 범위를, 누르면 숫자 입력창을 표시한다. 유효한 숫자는 입력 즉시 반영한다.
    private func pageNumberControl(displaysTwoPages: Bool) -> some View {
        let label = pageLabel(displaysTwoPages: displaysTwoPages)
        // 글자 크기를 키우면 쪽수 칸도 같이 넓혀서 "1…"처럼 잘리지 않게 한다
        let width = (displaysTwoPages ? max(96, CGFloat(label.count) * 12) : 64) * pageControlsScale

        // 입력 필드는 계속 유지해 숫자를 누르는 즉시 포커스를 받을 수 있게 함.
        return TextField("", text: $pageInput)
            .keyboardType(.numberPad)
            .multilineTextAlignment(.center)
            .monospacedDigit()
            .frame(width: width, height: 44 * pageControlsScale)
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
            .accessibilityLabel(voiceOver("reading.pages.input", "이동할 페이지"))
            .overlay {
                if !isPageInputFocused {
                    Button {
                        prepareForPageNavigation()
                        pageInput = String(displayedPage)
                        isPageInputFocused = true
                    } label: {
                        Text(label)
                            .monospacedDigit()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(voiceOver("reading.pages.select", "페이지 선택"))
                    .accessibilityValue(voiceOver("reading.pages.current", "\(label)쪽"))
                }
            }
            .disabled(pageCount <= 0)
    }

    /// 두 쪽 표시에서는 같은 펼침에 속하는 쪽을 '1–2', '3–4'처럼 표시한다.
    private func pageLabel(displaysTwoPages: Bool) -> String {
        guard displaysTwoPages, pageCount > 0 else {
            return String(displayedPage)
        }

        let first = displayedPage - (displayedPage - 1) % 2
        let last = first < pageCount ? first + 1 : first
        return first == last ? String(first) : "\(first)–\(last)"
    }

    /// 한 쪽 표시는 한 쪽씩, 두 쪽 표시는 펼침 시작 쪽을 기준으로 두 쪽씩 이동한다.
    private func adjacentPage(by direction: Int, displaysTwoPages: Bool) -> Int? {
        guard pageCount > 0 else { return nil }

        // 두 쪽 표시는 현재 펼침의 시작 쪽수(1, 3, 5, ...)에서 이전/다음 펼침으로 이동.
        let firstPage = displaysTwoPages
            ? displayedPage - (displayedPage - 1) % 2
            : displayedPage
        let step = displaysTwoPages ? 2 : 1
        let target = firstPage + direction * step

        guard (1...pageCount).contains(target) else { return nil }
        return target
    }

    private func registerReaderControlInteraction() {
        lastReaderControlInteractionAt = Date()
        pendingHistoryAction?.cancel()
        pendingHistoryAction = nil
    }

    /// 도구·실시간 현황을 누른 가ᄐ은 탭이 같은 실행 처리되지 않도록 한 후 실행한다.
    private func requestHistoryAction(undoing: Bool) {
        let requestedAt = Date()
        pendingHistoryAction?.cancel()
        pendingHistoryAction = Task { @MainActor in
            do {
                try await Task.sleep(for: .milliseconds(100))
            } catch {
                return
            }

            guard requestedAt.timeIntervalSince(lastReaderControlInteractionAt) > 0.15 else {
                return
            }

            performHistoryAction(undoing: undoing)
            pendingHistoryAction = nil
        }
    }

    private func performHistoryAction(undoing: Bool) {
        isPenWidthPresented = false
        isTextSizePresented = false
        selectedActiveReaderID = nil
        isPageInputFocused = false
        if undoing { annotations.undo() }
        else { annotations.redo() }
    }

    private func prepareForPageNavigation() {
        isPenWidthPresented = false
        isTextSizePresented = false
        annotations.prepareForPageNavigation()
    }

    private func movePage(by direction: Int, displaysTwoPages: Bool) {
        guard let page = adjacentPage(
            by: direction,
            displaysTwoPages: displaysTwoPages
        ) else { return }

        prepareForPageNavigation()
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

        prepareForPageNavigation()
        updateCurrentPage(page)
        pageInput = String(page)
        isPageInputFocused = false
    }

    /// 대화의 장 전체보기에서 고른 대화를 연다. 열 수 있을 때까지 기다렸다가 한 번만 연다.
    private func openPendingDiscussionIfReady() {
        guard let target = pendingDiscussion,
              discussions.visibleDiscussions.contains(where: { $0.id == target.discussionID }) else { return }
        discussions.select(target.discussionID)
        if discussions.selectedID == target.discussionID {
            pendingDiscussion = nil
        }
    }

    /// 손으로 넘기기·화살표·숫자 입력 모두 내 참여 정보의 같은 쪽수를 갱신한다.
    /// 가장 멀리 읽은 쪽수가 아닌 현재 위치를 저장한다. 완독자의 진도율은 finishedAt으로 100%를 유지한다.
    private func updateCurrentPage(_ page: Int) {
        guard pageCount > 0, !isSavingProgress else { return }
        let target = min(max(page, 1), pageCount)
        if target != participant.currentPage { annotations.resetHistoryForPageChange() }
        participant.currentPage = target
    }

    /// 실제 EPUB 전체 쪽수와 마지막 쪽수가 모두 저장된 뒤 화면을 닫는다.
    /// 실패하면 리더에 머물러 현재 위치로 재시도할 수 있다.
    private func saveProgressAndDismiss() {
        guard !isSavingProgress else { return }
        isPenWidthPresented = false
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
        let totalPageCount = pageCount
        let participant = participant

        Task { @MainActor in
            if await progressViewModel.save(
                book: book, participant: participant, page: page, totalPageCount: totalPageCount,
                bookService: services.book, roomService: services.room
            ) {
                dismiss()
            }
        }
    }
}


/// 시트 크기 정책만 교체하고 작성 화면의 SwiftUI 식별성은 유지한다.
private nonisolated struct ReadingDiscussionComposerSizing: PresentationSizing {
    let isCompact: Bool

    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        if isCompact {
            return AutomaticPresentationSizing.automatic.proposedSize(for: root, context: context)
        }
        return FittedPresentationSizing.fitted.proposedSize(for: root, context: context)
    }
}

#Preview("세로", traits: .portrait) {
    @Previewable @StateObject var epubLoader = EPUBDocumentLoader()

    NavigationStack {
        ReadingView(
            book: .mock,
            participant: Participant(roomId: Room.mock.id, userId: "preview-user", color: .color1),
            epubLoader: epubLoader,
            room: .mock,
            documentURL: Bundle.main.url(forResource: "Sample", withExtension: "epub")
        )
    }
}

#Preview("가로", traits: .landscapeLeft) {
    @Previewable @StateObject var epubLoader = EPUBDocumentLoader()

    NavigationStack {
        ReadingView(
            book: .mock,
            participant: Participant(roomId: Room.mock.id, userId: "preview-user", color: .color1),
            epubLoader: epubLoader,
            room: .mock,
            documentURL: Bundle.main.url(forResource: "Sample", withExtension: "epub")
        )
    }
}
