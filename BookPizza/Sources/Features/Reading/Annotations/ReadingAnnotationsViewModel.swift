import Combine
import Foundation

/// 방 안의 메모를 구독하고, 편집 중인 내용과 서버 내용을 합쳐 화면에 전달한다.
/// 화면은 이 객체에 작업을 요청하고, 실제 Firebase 접근은 주입된 서비스가 처리한다.
@MainActor
final class ReadingAnnotationsViewModel: ObservableObject {
    enum Tool { case read, text, draw, erase, image, audio, discussion }

    // 현재 보이는 쪽의 메모와 도구·선택 상태. 값이 바뀌면 화면도 갱신된다.
    @Published private(set) var annotations: [Annotation] = []
    @Published private(set) var selectedID: String?
    @Published private(set) var tool: Tool
    @Published private(set) var roomMode: RoomMode?
    @Published private(set) var penWidth: Double
    @Published private(set) var textFontSize: Double = 18
    @Published private(set) var areAnnotationsVisible = true
    @Published private(set) var errorResource: LocalizedStringResource?
    var errorMessage: String? {
        errorResource.map { VoiceOverLocalization(isVoiceOverEnabled: false)($0) }
    }
    @Published private(set) var inspectedAnnotation: Annotation?
    /// 다른 참여자의 메모를 눌렀을 때 쪽 상단에 잠깐 띄우는 작성자 이름표
    @Published private(set) var authorTag: AnnotationAuthorTag?
    @Published private(set) var participantColors: [String: ParticipantColor] = [:]
    @Published private(set) var attachmentPlacement: AnnotationPlacement?
    @Published private(set) var playingAudioID: String?
    @Published private(set) var loadingAudioID: String?
    @Published private(set) var placementHintMessage: String?
    @Published private(set) var canUndo = false
    @Published private(set) var canRedo = false

    let roomID: String
    let bookID: String
    let userID: String
    let discussions: ReadingDiscussionsViewModel?
    private var hasShownFingerDrawingHint = false
    private let initialColor: ParticipantColor
    var color: ParticipantColor { participantColors[userID] ?? initialColor }
    // 기록 선택으로 페이지 전체를 잠그지 않는다. 기록 위 드래그의 우선순위는 각 뷰에서 정한다.
    // iPhone의 펜·지우개는 같은 손가락을 필기에 쓰므로 그 경우만 기존 제한을 유지한다.
    var blocksPageTurning: Bool {
        let isFingerDrawing = AppLayout.isPhone && (tool == .draw || tool == .erase)
        return areAnnotationsVisible && isFingerDrawing
    }
    var usesDrawingCanvas: Bool { areAnnotationsVisible && (tool == .draw || tool == .erase) }

    // service는 메모의 내용·위치, mediaService는 이미지·음성 파일을 담당한다.
    private let service: any AnnotationService
    private let mediaService: (any AnnotationMediaService)?
    private let penSettings: ReadingPenSettings
    private let audioPlayback = AnnotationAudioPlayback()
    private var audioTask: Task<Void, Never>?
    private var audioRequestID = UUID()
    private var authorTagTask: Task<Void, Never>?
    private var uploads: Set<String> = []
    private var removedDocuments: Set<String> = []
    private var scope: AnnotationScope?
    private var subscription: AnyCancellable?
    private var colorSubscription: AnyCancellable?
    private var colorObservationID = UUID()
    private var observationID = UUID()
    // remote는 서버에서 받은 값, drafts는 아직 전송 중이거나 편집 중인 내 변경이다.
    // 서버 응답이 늦어도 drafts를 먼저 표시해 입력한 글자가 되돌아가지 않게 한다.
    private var remote: [String: Annotation] = [:]
    private var drafts: [String: Annotation] = [:]
    private var persisted: Set<String> = []
    private var newDrafts: Set<String> = []
    private var dirty: Set<String> = []
    private var deleted: Set<String> = []
    // 메모마다 변경 번호와 저장 작업을 따로 둬, 연속 입력의 생성·수정·삭제 순서를 지킨다.
    private var revisions: [String: Int] = [:]
    private var workers: [String: Task<Void, Never>] = [:]
    private var editorCommit: (() -> Void)?
    private var drawingCommits: [ObjectIdentifier: () -> Void] = [:]
    private var placementHintTask: Task<Void, Never>?
    private var discussionObservation: AnyCancellable?
    private var history = ReadingAnnotationHistory()
    private struct HistoryBaseline { let value: Annotation? }
    private var pendingHistory: [String: HistoryBaseline] = [:]
    private var historyEnabled = false
    // 삭제한 첨부는 로컬 임시 사본만 남기고, 실행 취소 때 다시 업로드한다.
    private var historyMediaFiles: [String: AnnotationMediaFile] = [:]
    private var removedMedia: Set<String> = []

    init(bookID: String, participant: Participant, service: any AnnotationService,
         mediaService: (any AnnotationMediaService)? = nil,
         discussions: ReadingDiscussionsViewModel? = nil,
         penSettings: ReadingPenSettings = ReadingPenSettings(), roomMode: RoomMode? = .basic) {
        self.bookID = bookID
        self.roomMode = roomMode
        tool = Self.defaultTool(for: roomMode)
        roomID = participant.roomId
        userID = participant.userId
        initialColor = participant.color
        self.service = service
        self.mediaService = mediaService
        self.discussions = discussions
        self.penSettings = penSettings
        penWidth = penSettings.loadWidth()
        discussionObservation = discussions?.objectWillChange.sink { [weak self] in
            self?.objectWillChange.send()
        }
    }

    /// 현재 보이는 쪽이 바뀌면 이전 편집을 마무리하고 그 쪽의 실시간 구독으로 교체한다.
    func observe(_ newScope: AnnotationScope?) {
        guard newScope != scope || subscription == nil else { return }
        finishEditing()
        clearHistory()
        historyEnabled = newScope != nil
        stopAudio()
        inspectedAnnotation = nil
        dismissAuthorTag()
        subscription = nil
        observationID = UUID()
        scope = newScope
        remote = [:]
        refresh()
        guard let newScope else { return }
        startObservingColors()
        let token = observationID
        subscription = service.observe(scope: newScope, viewerID: userID) { [weak self] result in
            guard let self, self.observationID == token else { return }
            switch result {
            case .success(let values):
                self.remote = Dictionary(uniqueKeysWithValues: values.map { ($0.id, $0) })
                // Firestore의 낙관적 로컬 snapshot은 서버 생성 성공을 뜻하지 않는다.
                self.persisted.formUnion(values.map(\.id).filter { !self.newDrafts.contains($0) })
                // 서버 에코가 입력 중인 텍스트/커서를 되돌리지 않게 로컬 초안을 우선한다.
                for value in values where !self.dirty.contains(value.id)
                    && self.selectedID != value.id && !self.deleted.contains(value.id) {
                    self.drafts[value.id] = nil
                }
                self.refresh()
            case .failure:
                self.errorResource = LocalizedStringResource("reading.annotations.error.loadFailed", defaultValue: "메모를 불러오지 못했어요.", table: "VoiceOver")
            }
        }
    }

    func stopObserving() {
        finishEditing()
        historyEnabled = false
        clearHistory()
        stopAudio()
        hidePlacementHint()
        attachmentPlacement = nil
        subscription = nil
        observationID = UUID()
        colorSubscription = nil
        colorObservationID = UUID()
        // 전송 중인 쓰기는 취소하지 않는다. 완료 전에 취소하면 생성/삭제 순서가 꼬일 수 있다.
    }

    /// 작성 당시 색보다 현재 참여자 색을 우선하므로, 색 변경이 기존 메모에도 반영된다.
    func displayColor(for annotation: Annotation) -> ParticipantColor {
        participantColors[annotation.authorId]
            ?? (annotation.authorId == userID ? color : annotation.color)
    }

    private func startObservingColors() {
        guard colorSubscription == nil else { return }
        let token = UUID()
        colorObservationID = token
        colorSubscription = service.observeColors(roomID: roomID, viewerID: userID) { [weak self] result in
            guard let self, self.colorObservationID == token else { return }
            switch result {
            case .success(let colors): self.participantColors = colors
            case .failure:
                self.errorResource = LocalizedStringResource("reading.annotations.error.participantsFailed", defaultValue: "참여자 정보를 불러오지 못했어요.", table: "VoiceOver")
            }
        }
    }

    func canUseTool(_ value: Tool) -> Bool {
        switch value {
        case .read: true
        case .discussion: roomMode != nil
        case .text, .draw, .erase: roomMode == .basic
        case .image: roomMode == .basic || roomMode == .image
        case .audio: roomMode == .basic || roomMode == .voice
        }
    }

    func setRoomMode(_ mode: RoomMode) {
        guard roomMode != mode else { return }
        // 이전 모드의 입력을 먼저 마무리한 뒤, 허용되지 않는 도구와 첨부 초안을 닫는다.
        finishEditing()
        roomMode = mode
        if tool == .read || !canUseTool(tool) {
            tool = Self.defaultTool(for: mode)
            hidePlacementHint()
            discussions?.close()
            attachmentPlacement = nil
            stopAudio()
        }
    }

    // 방 정보가 아직 없거나 책 미리보기인 경우에만 입력 없는 읽기 상태를 사용한다.
    private static func defaultTool(for mode: RoomMode?) -> Tool {
        switch mode {
        case .basic: .text
        case .voice: .audio
        case .image: .image
        case nil: .read
        }
    }

    func setPenWidth(_ width: Double) {
        guard let width = ReadingPenSettings.validatedWidth(width), width != penWidth else { return }
        penSettings.saveWidth(width)
        penWidth = width
    }

    /// 선택한 내 텍스트만 수정하고, 이후 새 메모에도 같은 글자 크기를 사용한다.
    func setTextFontSize(_ size: Double) {
        guard canUseTool(.text), areAnnotationsVisible, tool == .text, size.isFinite else { return }
        let range = Annotation.textFontSizeRange
        let size = min(max(size.rounded(), range.lowerBound), range.upperBound)
        textFontSize = size
        guard let id = selectedID, var value = editable(id), value.isText,
              value.fontSize != size else { return }
        beginPendingHistory(id: id, before: value)
        value.fontSize = size
        changed(value, debounce: true)
    }

    func setTool(_ value: Tool) {
        guard canUseTool(value), areAnnotationsVisible || value == .read else { return }
        finishEditing()
        hidePlacementHint()
        dismissAuthorTag()
        discussions?.close()
        if value == .audio { stopAudio() }
        tool = value
        switch value {
        case .discussion: placementHintMessage = "원하는 곳을 터치하여 대화의 장을 만드세요."
        case .image: placementHintMessage = "원하는 곳을 터치하여 이미지를 첨부하세요."
        case .audio: placementHintMessage = "원하는 곳을 터치하여 음성 녹음을 하세요."
        case .draw, .erase:
            if AppLayout.isPhone && !hasShownFingerDrawingHint {
                hasShownFingerDrawingHint = true
                placementHintMessage = "필기·지우개 사용 중에는 화면 아래의 페이지 이동 버튼으로 넘겨주세요."
            }
        default: break
        }
        if placementHintMessage != nil {
            let duration: Double = AppLayout.isPhone && (value == .draw || value == .erase) ? 4 : 2
            placementHintTask = Task { @MainActor [weak self] in
                do { try await Task.sleep(for: .seconds(duration)) } catch { return }
                guard !Task.isCancelled else { return }
                self?.placementHintMessage = nil
                self?.placementHintTask = nil
            }
        }
    }

    func selectDiscussion(_ id: String) {
        guard areAnnotationsVisible else { return }
        finishEditing()
        hidePlacementHint()
        // 기록 조회와 도구 선택은 별개다. 대화를 닫은 뒤에도 선택한 펜·지우개를 계속 쓴다.
        discussions?.select(id)
    }

    func beginMovingDiscussion(_ id: String, pageKey: String) -> Bool {
        guard areAnnotationsVisible,
              discussions?.canMove(id, pageKey: pageKey) == true else { return false }
        finishEditing()
        hidePlacementHint()
        discussions?.close()
        return true
    }

    func moveDiscussion(_ id: String, pageKey: String, x: Double, y: Double) {
        guard areAnnotationsVisible else { return }
        discussions?.move(id, pageKey: pageKey, x: x, y: y)
    }

    private func hidePlacementHint() {
        placementHintTask?.cancel()
        placementHintTask = nil
        placementHintMessage = nil
    }

    /// 쪽수 입력·화살표 이동에서는 편집만 끝내고 선택한 도구는 유지한다.
    func prepareForPageNavigation() {
        finishEditing()
        hidePlacementHint()
        attachmentPlacement = nil
        discussions?.close()
    }

    /// 보기만 켜고 끈다. 메모를 삭제하거나 다른 참여자의 표시 상태를 바꾸지는 않는다.
    func toggleAnnotationsVisibility() {
        finishEditing()
        stopAudio()
        attachmentPlacement = nil
        inspectedAnnotation = nil
        hidePlacementHint()
        discussions?.close()
        areAnnotationsVisible.toggle()
    }

    /// 페이지를 누른 위치는 기준 페이지의 0~1 비율 좌표로 전달받는다.
    func tapPage(pageKey: String, x: Double, y: Double) {
        guard areAnnotationsVisible else { return }
        switch tool {
        case .text: create(pageKey: pageKey, x: x, y: y)
        case .discussion:
            guard scope?.pageKeys.contains(pageKey) == true, x.isFinite, y.isFinite else { return }
            hidePlacementHint()
            finishEditing()
            discussions?.beginCreating(pageKey: pageKey, x: min(max(x, 0), 1), y: min(max(y, 0), 1))
        case .image, .audio:
            finishEditing()
            stopAudio()
            guard attachmentPlacement == nil, let scope, scope.pageKeys.contains(pageKey) else { return }
            hidePlacementHint()
            attachmentPlacement = AnnotationPlacement(
                scope: scope, pageKey: pageKey, x: min(max(x, 0), 0.65), y: min(max(y, 0), 0.85),
                kind: tool == .image ? .image : .audio
            )
        case .read, .draw, .erase: break
        }
    }

    func dismissAttachmentPlacement() { attachmentPlacement = nil }

    /// 파일 업로드 후, 파일 경로·페이지·위치를 담은 메모 저장을 요청한다.
    /// true는 업로드 후 메모 저장을 예약했다는 뜻이며, 메모 서버 저장 실패는 별도로 표시된다.
    func saveAttachment(_ file: AnnotationMediaFile, at placement: AnnotationPlacement) async -> Bool {
        guard canUseTool(file.kind == .image ? .image : .audio), let mediaService, file.kind == placement.kind,
              placement.scope.roomId == roomID, placement.scope.bookId == bookID,
              placement.scope.pageKeys.contains(placement.pageKey),
              annotation(placement.id) == nil, !uploads.contains(placement.id) else { return false }
        let path = AnnotationAttachment.path(roomId: roomID, authorId: userID,
                                             annotationId: placement.id, kind: file.kind)
        let width = file.kind == .image ? 0.35 : 0.24
        let ratio = file.aspectRatio ?? 1
        let height = file.kind == .image ? min(max(width * 0.75 / max(ratio, 0.01), 0.075), 0.55) : 0.075
        let value = Annotation(
            id: placement.id, roomId: roomID, bookId: bookID, authorId: userID,
            editionID: placement.scope.editionID, pageKey: placement.pageKey, color: color,
            text: "", attachment: AnnotationAttachment(kind: file.kind, storagePath: path, duration: file.duration),
            x: min(placement.x, 1 - width), y: min(placement.y, 1 - height),
            width: width, height: height, fontSize: 18, createdAt: .now, updatedAt: .now
        )
        guard value.isValid else {
            errorResource = LocalizedStringResource("reading.annotations.error.fileSaveFailed", defaultValue: "파일을 저장하지 못했어요.", table: "VoiceOver")
            return false
        }
        uploads.insert(placement.id)
        defer { uploads.remove(placement.id) }
        do {
            try await mediaService.upload(file, path: path)
            drafts[value.id] = value
            newDrafts.insert(value.id)
            changed(value, debounce: false)
            recordHistory(before: nil, after: value)
            return true
        } catch {
            errorResource = LocalizedStringResource("reading.annotations.error.fileSaveFailed", defaultValue: "파일을 저장하지 못했어요.", table: "VoiceOver")
            return false
        }
    }

    func mediaFile(for note: Annotation) async throws -> URL {
        guard let mediaService, let attachment = note.attachment else { throw AnnotationError.invalidData }
        return try await mediaService.localFile(path: attachment.storagePath)
    }

    func toggleAudio(_ id: String) {
        guard areAnnotationsVisible, let value = annotation(id), value.attachment?.kind == .audio else { return }
        if playingAudioID == id || loadingAudioID == id { stopAudio(); return }
        stopAudio()
        let request = UUID()
        audioRequestID = request
        loadingAudioID = id
        audioTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let url = try await self.mediaFile(for: value)
                try Task.checkCancellation()
                guard self.audioRequestID == request else { return }
                self.audioPlayback.onFinish = { [weak self] in
                    guard let self, self.audioRequestID == request else { return }
                    self.playingAudioID = nil
                }
                try self.audioPlayback.play(url: url)
                self.playingAudioID = id
            } catch is CancellationError {
            } catch {
                if self.audioRequestID == request { self.errorResource = LocalizedStringResource("reading.annotations.error.playbackFailed", defaultValue: "음성을 재생하지 못했어요.", table: "VoiceOver") }
            }
            if self.audioRequestID == request { self.loadingAudioID = nil }
        }
    }

    func stopAudio() {
        audioRequestID = UUID()
        audioTask?.cancel()
        audioTask = nil
        audioPlayback.stop()
        playingAudioID = nil
        loadingAudioID = nil
    }

    func create(pageKey: String, x: Double, y: Double) {
        finishEditing()
        guard canUseTool(.text), areAnnotationsVisible, tool == .text, let scope, scope.pageKeys.contains(pageKey) else { return }
        let value = Annotation(
            id: UUID().uuidString, roomId: roomID, bookId: bookID, authorId: userID,
            editionID: scope.editionID, pageKey: pageKey, color: color, text: "",
            x: min(max(x, 0), 0.6), y: min(max(y, 0), 0.85), width: 0.4, height: 0.15,
            fontSize: textFontSize, createdAt: .now, updatedAt: .now
        )
        drafts[value.id] = value
        newDrafts.insert(value.id)
        selectedID = value.id
        beginPendingHistory(id: value.id, before: nil)
        refresh()
    }

    func select(_ id: String) {
        guard areAnnotationsVisible, let value = annotation(id), !value.isDrawing,
              value.authorId == userID, !deleted.contains(id) else { return }
        let requiredTool: Tool = value.isText ? .text : (value.attachment?.kind == .image ? .image : .audio)
        guard canUseTool(requiredTool) else { inspect(id); return }
        dismissAuthorTag()
        if selectedID != id { finishEditing() }
        drafts[id] = annotation(id)
        selectedID = id
        if let selected = annotation(id), selected.isText { textFontSize = selected.fontSize }
        refresh()
    }

    func inspect(_ id: String) {
        guard areAnnotationsVisible else { return }
        finishEditing()
        guard let value = annotation(id), !value.isDrawing else { return }
        inspectedAnnotation = value
    }

    func dismissInspection() { inspectedAnnotation = nil }

    /// 다른 참여자의 메모 작성자를 이름표로 잠깐 보여 준다. 같은 메모를 다시 누르면 표시 시간을 새로 시작한다.
    /// - 닉네임·토핑은 대화의 장 참여자 목록에서 찾고, 목록에 없으면 방을 나간 참여자로 본다
    func showAuthor(of id: String) {
        guard areAnnotationsVisible, let value = annotation(id), value.authorId != userID else { return }
        finishEditing()
        let member = discussions?.members[value.authorId]
        let color = member?.participant.color ?? participantColors[value.authorId]
        let nickname = member.map { member in
            let trimmed = member.user?.nickname.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty ? Self.unnamedMemberTitle : trimmed
        }
        authorTag = AnnotationAuthorTag(
            annotationID: value.id,
            pageKey: value.pageKey,
            nickname: nickname,
            character: color.flatMap(RoomCardCharacter.init(participantColor:))
        )
        authorTagTask?.cancel()
        authorTagTask = Task { [weak self] in
            try? await Task.sleep(for: Self.authorTagDuration)
            guard !Task.isCancelled else { return }
            self?.authorTag = nil
        }
    }

    func dismissAuthorTag() {
        authorTagTask?.cancel()
        authorTagTask = nil
        if authorTag != nil { authorTag = nil }
    }

    /// 이름표를 보여 주는 시간 (그 뒤 자동으로 닫힘)
    static let authorTagDuration: Duration = .milliseconds(2500)
    /// 참여자 정보는 있지만 닉네임을 불러오지 못했을 때
    private static let unnamedMemberTitle = "멤버"

    /// UITextView의 한글 조합 중 텍스트까지 확정한 뒤 페이지 이동/완료를 수행한다.
    func registerEditor(id: String, commit: @escaping () -> Void) {
        guard selectedID == id else { return }
        editorCommit = commit
    }

    func registerDrawingEditor(_ id: ObjectIdentifier, commit: @escaping () -> Void) {
        drawingCommits[id] = commit
    }

    func unregisterDrawingEditor(_ id: ObjectIdentifier) {
        drawingCommits[id] = nil
    }

    /// 펜 한 획의 데이터와 고유 ID를 받는다. 캔버스 전체가 아닌 획 단위로 저장한다.
    @discardableResult
    func saveStroke(id: String, pageKey: String, data: Data) -> Bool {
        guard canUseTool(.draw) else { return false }
        guard !data.isEmpty, data.count <= 512 * 1024 else {
            errorResource = LocalizedStringResource("reading.annotations.error.drawingSaveFailed", defaultValue: "필기를 저장하지 못했어요.", table: "VoiceOver")
            return false
        }
        if var value = editable(id) {
            guard value.isDrawing, value.pageKey == pageKey else { return false }
            if value.drawingData != data {
                let before = value
                value.drawingData = data
                changed(value, debounce: true)
                recordHistory(before: before, after: value)
            }
            return true
        }
        guard annotation(id) == nil, !deleted.contains(id),
              let scope, scope.pageKeys.contains(pageKey) else { return false }
        let value = Annotation(
            id: id, roomId: roomID, bookId: bookID, authorId: userID,
            editionID: scope.editionID, pageKey: pageKey, color: color,
            text: "", drawingData: data, x: 0, y: 0, width: 1, height: 1,
            fontSize: 18, createdAt: .now, updatedAt: .now
        )
        drafts[id] = value
        newDrafts.insert(id)
        changed(value, debounce: true)
        recordHistory(before: nil, after: value)
        return true
    }

    /// 펜 획 → 한글 조합 중인 텍스트 순서로 확정하고 선택을 해제한다. 빈 텍스트 상자는 제거한다.
    func finishEditing() {
        for commit in Array(drawingCommits.values) { commit() }
        guard selectedID != nil || editorCommit != nil else {
            finishPendingHistory()
            return
        }
        let commit = editorCommit
        editorCommit = nil
        commit?()
        if let id = selectedID, let value = annotation(id) {
            if value.isText && value.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                delete(id)
            } else {
                startWorker(id, debounce: false)
            }
        }
        selectedID = nil
        finishPendingHistory()
        refresh()
    }

    func updateText(id: String, text: String) {
        guard var value = editable(id), value.isText else { return }
        let limited = String(text.prefix(2000))
        guard value.text != limited else { return }
        beginPendingHistory(id: id, before: value)
        value.text = limited
        changed(value, debounce: true)
    }

    /// 드래그 중에는 화면만 갱신하고, 손을 놓을 때 persist=true로 최종 위치를 저장한다.
    func updateFrame(id: String, x: Double, y: Double, width: Double, height: Double,
                     persist: Bool) {
        guard var value = editable(id), !value.isDrawing,
              [x, y, width, height].allSatisfy(\.isFinite) else { return }
        beginPendingHistory(id: id, before: value)
        value.width = min(max(width, 0.2), 1)
        value.height = min(max(height, 0.075), 1)
        value.x = min(max(x, 0), 1 - value.width)
        value.y = min(max(y, 0), 1 - value.height)
        value.updatedAt = .now
        drafts[id] = value
        dirty.insert(id)
        revisions[id, default: 0] += 1
        refresh()
        if persist { endPendingHistory(id) }
        if persist { startWorker(id, debounce: false) }
    }

    func delete(_ id: String) {
        guard let value = editable(id) else { return }
        if playingAudioID == id || loadingAudioID == id { stopAudio() }
        // 키보드가 남지 않도록 실제 editor도 종료한다. 완료 콜백은 재귀 호출하지 않는다.
        if selectedID == id {
            let commit = editorCommit
            editorCommit = nil
            commit?()
            selectedID = nil
        }
        endPendingHistory(id)
        let before = annotation(id) ?? value
        drafts[id] = before
        deleted.insert(id)
        dirty.insert(id)
        revisions[id, default: 0] += 1
        refresh()
        recordHistory(before: before, after: nil)
        startWorker(id, debounce: false)
    }

    /// 지우개 한 번의 문지르기로 지워진 여러 획을 한 작업으로 묶는다.
    func beginEraseHistory() {
        finishPendingHistory()
        history.beginGroup()
    }

    func endEraseHistory() {
        history.endGroup()
        updateHistoryAvailability()
    }

    func undo() {
        finishEditing()
        guard let changes = history.undo() else { return }
        applyHistory(changes, undoing: true)
    }

    func redo() {
        finishEditing()
        guard let changes = history.redo() else { return }
        applyHistory(changes, undoing: false)
    }

    func resetHistoryForPageChange() {
        finishEditing()
        clearHistory()
    }

    private func beginPendingHistory(id: String, before: Annotation?) {
        guard historyEnabled, pendingHistory[id] == nil else { return }
        pendingHistory[id] = HistoryBaseline(value: before?.isValid == true ? before : nil)
    }

    private func endPendingHistory(_ id: String) {
        guard let baseline = pendingHistory.removeValue(forKey: id) else { return }
        let after = deleted.contains(id) ? nil : annotation(id)
        recordHistory(before: baseline.value, after: after)
    }

    private func finishPendingHistory() {
        for id in Array(pendingHistory.keys) { endPendingHistory(id) }
        history.endGroup()
        updateHistoryAvailability()
    }

    private func recordHistory(before: Annotation?, after: Annotation?) {
        let before = before?.isValid == true ? before : nil
        let after = after?.isValid == true ? after : nil
        guard historyEnabled, let value = after ?? before,
              value.authorId == userID, scope?.contains(value) == true else { return }
        history.record(.init(id: value.id, before: before, after: after))
        updateHistoryAvailability()
    }

    private func updateHistoryAvailability() {
        let hasPending = pendingHistory.contains { id, baseline in
            let after = deleted.contains(id) ? nil : annotation(id)
            return ReadingAnnotationHistory.Change(id: id, before: baseline.value,
                                                   after: after?.isValid == true ? after : nil).hasChanges
        }
        let undo = history.canUndo || hasPending
        let redo = history.canRedo && !hasPending
        if canUndo != undo { canUndo = undo }
        if canRedo != redo { canRedo = redo }
        cleanupHistoryMedia()
    }

    private func clearHistory() {
        history.clear()
        pendingHistory = [:]
        updateHistoryAvailability()
    }

    private func applyHistory(_ changes: [ReadingAnnotationHistory.Change], undoing: Bool) {
        stopAudio()
        inspectedAnnotation = nil
        for change in changes {
            let desired = undoing ? change.before : change.after
            guard let source = desired ?? change.before ?? change.after,
                  source.authorId == userID, scope?.contains(source) == true else { continue }
            var value = desired ?? source
            value.updatedAt = .now
            drafts[change.id] = value
            if desired == nil {
                deleted.insert(change.id)
            } else {
                deleted.remove(change.id)
                if !persisted.contains(change.id) || removedDocuments.contains(change.id) {
                    newDrafts.insert(change.id)
                }
            }
            dirty.insert(change.id)
            revisions[change.id, default: 0] += 1
            startWorker(change.id, debounce: false)
        }
        refresh()
        updateHistoryAvailability()
    }

    private func keepMediaForHistory(_ value: Annotation) async throws {
        guard let attachment = value.attachment, historyMediaFiles[value.id] == nil,
              history.referencedIDs.contains(value.id) || !deleted.contains(value.id) else { return }
        guard let mediaService else { throw AnnotationError.invalidData }
        let original = try await mediaService.localFile(path: attachment.storagePath)
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("reading-history-\(UUID().uuidString)")
            .appendingPathExtension(attachment.kind == .image ? "jpg" : "m4a")
        try FileManager.default.copyItem(at: original, to: copy)
        historyMediaFiles[value.id] = AnnotationMediaFile(url: copy, kind: attachment.kind,
                                                        duration: attachment.duration)
    }

    private func restoreMediaIfNeeded(_ value: Annotation) async throws {
        guard let attachment = value.attachment, removedMedia.contains(value.id) else { return }
        guard let mediaService, let file = historyMediaFiles[value.id] else { throw AnnotationError.invalidData }
        try await mediaService.upload(file, path: attachment.storagePath)
        removedMedia.remove(value.id)
    }

    private func cleanupHistoryMedia() {
        let retained = history.referencedIDs
        for (id, file) in historyMediaFiles where !retained.contains(id) && workers[id] == nil && !dirty.contains(id) {
            file.removeTemporaryFile()
            historyMediaFiles[id] = nil
            removedMedia.remove(id)
        }
    }

    func retry() {
        errorResource = nil
        subscription = nil
        colorSubscription = nil
        colorObservationID = UUID()
        observe(scope)
        for id in dirty { startWorker(id, debounce: false) }
    }

    private func annotation(_ id: String) -> Annotation? { drafts[id] ?? remote[id] }

    // 내 메모만 수정·삭제할 수 있게 확인한다. 서버의 접근 권한 검사는 보안 규칙에서도 필요하다.
    private func editable(_ id: String) -> Annotation? {
        guard let value = annotation(id), value.authorId == userID, !deleted.contains(id) else { return nil }
        return value
    }

    private func changed(_ value: Annotation, debounce: Bool) {
        var value = value
        value.updatedAt = .now
        drafts[value.id] = value
        dirty.insert(value.id)
        revisions[value.id, default: 0] += 1
        refresh()
        startWorker(value.id, debounce: debounce)
    }

    /// 서버 값에 내 초안을 덮어 합친 뒤, 삭제 예정인 메모와 현재 쪽 밖의 메모를 제외한다.
    private func refresh() {
        var values = remote
        values.merge(drafts) { _, local in local }
        annotations = values.values.filter {
            !deleted.contains($0.id) && scope?.contains($0) == true
        }.sorted {
            $0.createdAt == $1.createdAt ? $0.id < $1.id : $0.createdAt < $1.createdAt
        }
        if let inspected = inspectedAnnotation {
            inspectedAnnotation = annotations.first { $0.id == inspected.id }
        }
        updateHistoryAvailability()
    }

    /// 메모별 직렬 쓰기. 입력은 합치되 생성→수정→삭제 순서를 지킨다.
    private func startWorker(_ id: String, debounce: Bool) {
        guard workers[id] == nil, dirty.contains(id) else { return }
        workers[id] = Task { @MainActor [self] in
            defer { workers[id] = nil; cleanupHistoryMedia() }
            if debounce { try? await Task.sleep(for: .milliseconds(350)) }
            while dirty.contains(id), let value = drafts[id] {
                let revision = revisions[id, default: 0]
                let isDelete = deleted.contains(id)
                // 입력 중 빈 초안은 전송하지 않는다. 완료 시에만 제거한다.
                if !isDelete && !value.isValid { return }
                do {
                    if isDelete {
                        try await keepMediaForHistory(value)
                        if persisted.contains(id), !removedDocuments.contains(id) {
                            try await service.delete(value, actorID: userID)
                            removedDocuments.insert(id)
                        }
                        if let attachment = value.attachment {
                            guard let mediaService else { throw AnnotationError.invalidData }
                            removedMedia.insert(id)
                            try await mediaService.delete(path: attachment.storagePath)
                        }
                    } else {
                        try await restoreMediaIfNeeded(value)
                        if persisted.contains(id), !removedDocuments.contains(id) {
                            try await service.update(value, actorID: userID)
                        } else {
                            try await service.create(value, actorID: userID)
                            persisted.insert(id)
                            newDrafts.remove(id)
                            removedDocuments.remove(id)
                        }
                    }
                    if revisions[id] != revision {
                        // 빠른 서버 응답에서도 매 키 입력을 별도 쓰기로 보내지 않는다.
                        // 삭제는 기다리지 않고, 그 밖의 변경만 다음 묶음으로 합친다.
                        if !deleted.contains(id) { try? await Task.sleep(for: .milliseconds(350)) }
                        continue
                    }
                    dirty.remove(id)
                    if isDelete {
                        remote[id] = nil
                        drafts[id] = nil
                        persisted.remove(id)
                        newDrafts.remove(id)
                        deleted.remove(id)
                        removedDocuments.remove(id)
                    } else {
                        if scope?.contains(value) == true { remote[id] = value }
                        if selectedID != id { drafts[id] = nil }
                    }
                    refresh()
                } catch {
                    // 실패한 이전 요청보다 나중에 실행 취소가 들어왔다면 최신 상태를 먼저 반영한다.
                    if revisions[id] != revision { continue }
                    errorResource = LocalizedStringResource("reading.annotations.error.saveFailed", defaultValue: "메모를 저장하지 못했어요.", table: "VoiceOver")
                    refresh()
                    return // 초안 유지. 사용자가 재시도하면 다시 전송한다.
                }
            }
        }
    }
}
