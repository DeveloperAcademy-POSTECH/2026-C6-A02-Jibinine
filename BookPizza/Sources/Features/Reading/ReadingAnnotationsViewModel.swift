import Combine
import Foundation

@MainActor
final class ReadingAnnotationsViewModel: ObservableObject {
    enum Tool { case read, text, draw }

    @Published private(set) var annotations: [Annotation] = []
    @Published private(set) var selectedID: String?
    @Published private(set) var tool: Tool = .read
    @Published private(set) var errorMessage: String?
    @Published private(set) var inspectedAnnotation: Annotation?
    @Published private(set) var participantColors: [String: ParticipantColor] = [:]

    let roomID: String
    let bookID: String
    let userID: String
    private let initialColor: ParticipantColor
    var color: ParticipantColor { participantColors[userID] ?? initialColor }
    var blocksPageTurning: Bool { tool != .read || selectedID != nil }

    private let service: any AnnotationService
    private var scope: AnnotationScope?
    private var subscription: AnyCancellable?
    private var colorSubscription: AnyCancellable?
    private var colorObservationID = UUID()
    private var observationID = UUID()
    private var remote: [String: Annotation] = [:]
    private var drafts: [String: Annotation] = [:]
    private var persisted: Set<String> = []
    private var newDrafts: Set<String> = []
    private var dirty: Set<String> = []
    private var deleted: Set<String> = []
    private var revisions: [String: Int] = [:]
    private var workers: [String: Task<Void, Never>] = [:]
    private var editorCommit: (() -> Void)?
    private var drawingCommits: [ObjectIdentifier: () -> Void] = [:]

    init(bookID: String, participant: Participant, service: any AnnotationService) {
        self.bookID = bookID
        roomID = participant.roomId
        userID = participant.userId
        initialColor = participant.color
        self.service = service
    }

    func observe(_ newScope: AnnotationScope?) {
        guard newScope != scope || subscription == nil else { return }
        finishEditing()
        inspectedAnnotation = nil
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
                self.errorMessage = "메모를 불러오지 못했어요."
            }
        }
    }

    func stopObserving() {
        finishEditing()
        subscription = nil
        observationID = UUID()
        colorSubscription = nil
        colorObservationID = UUID()
        // 전송 중인 쓰기는 취소하지 않는다. 완료 전에 취소하면 생성/삭제 순서가 꼬일 수 있다.
    }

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
                self.errorMessage = "참여자 정보를 불러오지 못했어요."
            }
        }
    }

    func setTool(_ value: Tool) {
        finishEditing()
        tool = value
    }

    func create(pageKey: String, x: Double, y: Double) {
        finishEditing()
        guard tool == .text, let scope, scope.pageKeys.contains(pageKey) else { return }
        let value = Annotation(
            id: UUID().uuidString, roomId: roomID, bookId: bookID, authorId: userID,
            editionID: scope.editionID, pageKey: pageKey, color: color, text: "",
            x: min(max(x, 0), 0.6), y: min(max(y, 0), 0.85), width: 0.4, height: 0.15,
            fontSize: 18, createdAt: .now, updatedAt: .now
        )
        drafts[value.id] = value
        newDrafts.insert(value.id)
        selectedID = value.id
        refresh()
    }

    func select(_ id: String) {
        guard let value = annotation(id), !value.isDrawing,
              value.authorId == userID, !deleted.contains(id) else { return }
        if selectedID != id { finishEditing() }
        drafts[id] = annotation(id)
        selectedID = id
        refresh()
    }

    func inspect(_ id: String) {
        finishEditing()
        guard let value = annotation(id), !value.isDrawing else { return }
        inspectedAnnotation = value
    }

    func dismissInspection() { inspectedAnnotation = nil }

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

    @discardableResult
    func saveStroke(id: String, pageKey: String, data: Data) -> Bool {
        guard !data.isEmpty, data.count <= 512 * 1024 else {
            errorMessage = "필기를 저장하지 못했어요."
            return false
        }
        if var value = editable(id) {
            guard value.isDrawing, value.pageKey == pageKey else { return false }
            if value.drawingData != data {
                value.drawingData = data
                changed(value, debounce: true)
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
        return true
    }

    func finishEditing() {
        for commit in Array(drawingCommits.values) { commit() }
        guard selectedID != nil || editorCommit != nil else { return }
        let commit = editorCommit
        editorCommit = nil
        commit?()
        if let id = selectedID, let value = annotation(id) {
            if value.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                delete(id)
            } else {
                startWorker(id, debounce: false)
            }
        }
        selectedID = nil
        refresh()
    }

    func updateText(id: String, text: String) {
        guard var value = editable(id), !value.isDrawing else { return }
        let limited = String(text.prefix(2000))
        guard value.text != limited else { return }
        value.text = limited
        changed(value, debounce: true)
    }

    func updateFrame(id: String, x: Double, y: Double, width: Double, height: Double,
                     persist: Bool) {
        guard var value = editable(id), !value.isDrawing,
              [x, y, width, height].allSatisfy(\.isFinite) else { return }
        value.width = min(max(width, 0.2), 1)
        value.height = min(max(height, 0.075), 1)
        value.x = min(max(x, 0), 1 - value.width)
        value.y = min(max(y, 0), 1 - value.height)
        value.updatedAt = .now
        drafts[id] = value
        dirty.insert(id)
        revisions[id, default: 0] += 1
        refresh()
        if persist { startWorker(id, debounce: false) }
    }

    func delete(_ id: String) {
        guard let value = editable(id) else { return }
        // 키보드가 남지 않도록 실제 editor도 종료한다. 완료 콜백은 재귀 호출하지 않는다.
        if selectedID == id {
            let commit = editorCommit
            editorCommit = nil
            commit?()
            selectedID = nil
        }
        drafts[id] = annotation(id) ?? value
        deleted.insert(id)
        dirty.insert(id)
        revisions[id, default: 0] += 1
        refresh()
        startWorker(id, debounce: false)
    }

    func retry() {
        errorMessage = nil
        subscription = nil
        colorSubscription = nil
        colorObservationID = UUID()
        observe(scope)
        for id in dirty { startWorker(id, debounce: false) }
    }

    private func annotation(_ id: String) -> Annotation? { drafts[id] ?? remote[id] }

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
    }

    /// 메모별 직렬 쓰기. 입력은 합치되 생성→수정→삭제 순서를 지킨다.
    private func startWorker(_ id: String, debounce: Bool) {
        guard workers[id] == nil, dirty.contains(id) else { return }
        workers[id] = Task { @MainActor [self] in
            defer { workers[id] = nil }
            if debounce { try? await Task.sleep(for: .milliseconds(350)) }
            while dirty.contains(id), let value = drafts[id] {
                let revision = revisions[id, default: 0]
                let isDelete = deleted.contains(id)
                // 입력 중 빈 초안은 전송하지 않는다. 완료 시에만 제거한다.
                if !isDelete && !value.isValid { return }
                do {
                    if isDelete {
                        if persisted.contains(id) { try await service.delete(value, actorID: userID) }
                    } else if persisted.contains(id) {
                        try await service.update(value, actorID: userID)
                    } else {
                        try await service.create(value, actorID: userID)
                        persisted.insert(id)
                        newDrafts.remove(id)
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
                    } else {
                        if scope?.contains(value) == true { remote[id] = value }
                        if selectedID != id { drafts[id] = nil }
                    }
                    refresh()
                } catch {
                    errorMessage = "메모를 저장하지 못했어요."
                    refresh()
                    return // 초안 유지. 사용자가 재시도하면 다시 전송한다.
                }
            }
        }
    }
}
