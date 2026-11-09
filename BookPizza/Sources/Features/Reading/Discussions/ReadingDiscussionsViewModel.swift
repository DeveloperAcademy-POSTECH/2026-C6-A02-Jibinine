import Combine
import Foundation

struct ReadingDiscussionComposer: Identifiable {
    let id = UUID()
    let discussion: Discussion
    let isEditing: Bool
}

/// 대화 작성·이동·투표·댓글을 관리한다. 생성 전에는 작성 시트만 표시한다.
@MainActor
final class ReadingDiscussionsViewModel: ObservableObject {
    @Published private(set) var discussions: [Discussion] = []
    @Published private(set) var members: [String: ReadingDiscussionMember] = [:]
    /// 카드와 시트 사이로 옮겨도 입력 중인 댓글을 유지한다. 화면을 닫으면 비운다.
    @Published var commentDraft = ""
    @Published private(set) var selectedID: String?
    @Published private(set) var comments: [DiscussionComment] = []
    @Published private(set) var composer: ReadingDiscussionComposer?
    @Published private(set) var isSaving = false
    @Published private(set) var isVoting = false
    @Published private(set) var isSendingComment = false
    @Published private(set) var isDeletingComment = false
    @Published private(set) var isSubmittingReport = false
    @Published private(set) var isDeleting = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var failedDeletion: Discussion?

    let userID: String
    let roomID: String
    let bookID: String
    private let service: any ReadingDiscussionService
    private var scope: AnnotationScope?
    private var pageNumbers: [String: Int] = [:]
    private var observationID = UUID()
    private var commentObservationID = UUID()
    private var memberObservationID = UUID()
    private var subscription: AnyCancellable?
    private var memberSubscription: AnyCancellable?
    private var commentSubscription: AnyCancellable?
    private struct PositionRequest {
        let id = UUID()
        let discussion: Discussion
        let x: Double
        let y: Double
    }
    @Published private var pendingPositions: [String: PositionRequest] = [:]
    private var positionWorkers: [String: Task<Void, Never>] = [:]

    init(bookID: String, participant: Participant, service: any ReadingDiscussionService) {
        self.bookID = bookID; roomID = participant.roomId; userID = participant.userId
        self.service = service
    }

    var visibleDiscussions: [Discussion] {
        guard members[userID] != nil else { return [] }
        return discussions.filter { members[$0.authorId] != nil }.map { discussion in
            guard let position = pendingPositions[discussion.id] else { return discussion }
            var value = discussion
            value.x = position.x; value.y = position.y
            return value
        }
    }

    var selectedDiscussion: Discussion? {
        visibleDiscussions.first { $0.id == selectedID }
    }

    var visibleComments: [DiscussionComment] {
        comments.filter { members[$0.authorId] != nil }
    }

    func observe(_ scope: AnnotationScope?, pageNumbers: [String: Int]) {
        self.pageNumbers = pageNumbers
        startObservingMembers()
        guard self.scope != scope || subscription == nil else { return }
        self.scope = scope
        subscription = nil
        let token = UUID()
        observationID = token
        if let selected = selectedDiscussion, scope?.pageKeys.contains(selected.pageKey) != true { close() }
        // 창 크기 변경으로 구독 범위만 바뀐 경우, 여전히 보이는 대화는 새 응답까지 유지한다.
        discussions = discussions.filter { discussion in
            scope?.editionID == discussion.editionID && scope?.pageKeys.contains(discussion.pageKey) == true
        }
        guard let scope else { return }
        subscription = service.observe(scope: scope, viewerID: userID) { [weak self] result in
            guard let self, self.observationID == token else { return }
            switch result {
            case .success(let values):
                self.discussions = values.sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }
                if let id = self.selectedID, !values.contains(where: { $0.id == id }) { self.close() }
            case .failure(let error):
                self.discussions = []
                self.close()
                self.report(error)
            }
        }
    }

    private func startObservingMembers() {
        guard memberSubscription == nil else { return }
        let token = UUID()
        memberObservationID = token
        memberSubscription = service.observeMembers(roomID: roomID, viewerID: userID) { [weak self] result in
            guard let self, self.memberObservationID == token else { return }
            switch result {
            case .success(let values):
                self.members = values
                if values[self.userID] == nil
                    || (self.selectedID != nil && self.selectedDiscussion == nil) { self.close() }
            case .failure(let error): self.members = [:]; self.close(); self.report(error)
            }
        }
    }

    func stopObserving() {
        subscription = nil; memberSubscription = nil
        observationID = UUID(); memberObservationID = UUID()
        close()
    }

    func beginCreating(pageKey: String, x: Double, y: Double) {
        guard composer == nil, !isSaving,
              let scope, let page = pageNumbers[pageKey], scope.pageKeys.contains(pageKey),
              x.isFinite, y.isFinite, (0...1).contains(x), (0...1).contains(y) else { return }
        close()
        composer = ReadingDiscussionComposer(discussion: Discussion(
            id: UUID().uuidString, roomId: roomID, bookId: bookID, authorId: userID,
            editionID: scope.editionID, pageKey: pageKey, page: page, x: x, y: y,
            title: "", body: "", options: [], votes: [:], commentCount: 0,
            createdAt: .now, updatedAt: .now, isDeleting: false
        ), isEditing: false)
    }

    func beginEditing(expectedID: String? = nil) {
        guard let value = selectedDiscussion, expectedID == nil || expectedID == value.id,
              value.authorId == userID, !isDeleting else { return }
        composer = ReadingDiscussionComposer(discussion: value, isEditing: true)
    }

    func cancelComposing() {
        guard !isSaving else { return }
        composer = nil
    }

    func pollIsLocked(for composer: ReadingDiscussionComposer) -> Bool {
        composer.discussion.hasVotes || discussions.first(where: { $0.id == composer.discussion.id })?.hasVotes == true
    }

    func save(title: String, body: String, options: [Discussion.PollOption],
              composer: ReadingDiscussionComposer) async {
        guard !isSaving, self.composer?.id == composer.id else { return }
        var value = composer.discussion
        value.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        value.body = body.trimmingCharacters(in: .whitespacesAndNewlines)
        value.options = options.map { .init(id: $0.id, text: $0.text.trimmingCharacters(in: .whitespacesAndNewlines)) }
        value.updatedAt = .now
        guard value.isValid else { report(ReadingDiscussionError.invalidData); return }
        isSaving = true
        defer { isSaving = false }
        do {
            if composer.isEditing { try await service.update(value, actorID: userID) }
            else {
                try await service.create(value, actorID: userID)
            }
            self.composer = nil
        } catch { report(error) }
    }

    func canMove(_ id: String, pageKey: String) -> Bool {
        guard members[userID] != nil, !isDeleting, composer == nil,
              let scope, scope.pageKeys.contains(pageKey) else { return false }
        return visibleDiscussions.contains {
            $0.id == id && $0.authorId == userID && $0.pageKey == pageKey && !$0.isDeleting
        }
    }

    /// 손을 놓은 위치를 먼저 표시하고, 같은 아이콘의 연속 이동은 순서대로 저장한다.
    /// 페이지를 나가더라도 이미 확정한 이동은 끝까지 저장한다.
    func move(_ id: String, pageKey: String, x: Double, y: Double) {
        guard canMove(id, pageKey: pageKey), x.isFinite, y.isFinite,
              let discussion = visibleDiscussions.first(where: { $0.id == id }) else { return }
        let x = min(max(x, 0), 1), y = min(max(y, 0), 1)
        guard discussion.x != x || discussion.y != y else { return }
        pendingPositions[id] = PositionRequest(discussion: discussion, x: x, y: y)
        guard positionWorkers[id] == nil else { return }
        positionWorkers[id] = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.positionWorkers[id] = nil }
            while let request = self.pendingPositions[id] {
                do {
                    try await self.service.move(request.discussion, x: request.x, y: request.y, actorID: self.userID)
                    if self.pendingPositions[id]?.id == request.id {
                        if let index = self.discussions.firstIndex(where: { $0.id == id }) {
                            self.discussions[index].x = request.x
                            self.discussions[index].y = request.y
                        }
                        self.pendingPositions[id] = nil
                    }
                } catch {
                    if self.pendingPositions[id]?.id == request.id { self.pendingPositions[id] = nil }
                    self.report(error)
                }
            }
        }
    }

    func select(_ id: String) {
        guard visibleDiscussions.contains(where: { $0.id == id }), members[userID] != nil else { return }
        if selectedID == id { return }
        close()
        selectedID = id
        let token = UUID()
        commentObservationID = token
        commentSubscription = service.observeComments(discussionID: id, roomID: roomID, viewerID: userID) { [weak self] result in
            guard let self, self.commentObservationID == token, self.selectedID == id else { return }
            switch result {
            case .success(let comments): self.comments = comments
            case .failure(let error): self.comments = []; self.report(error)
            }
        }
    }

    func close() {
        selectedID = nil; comments = []; commentDraft = ""
        commentSubscription = nil; commentObservationID = UUID()
    }

    func vote(optionID: String) async {
        guard !isVoting, !isDeleting, let value = selectedDiscussion,
              value.votes[userID] != optionID else { return }
        isVoting = true
        defer { isVoting = false }
        do {
            try await service.vote(in: value, optionID: optionID, actorID: userID)
        } catch { report(error) }
    }

    /// 작성 버튼을 연속 눌러도 동일 요청이 중복 전송되지 않는다. 실패하면 입력창은 유지한다.
    func sendComment(_ text: String, discussionID: String) async -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 2000, !isSendingComment, !isDeletingComment, !isDeleting,
              selectedID == discussionID, members[userID] != nil else { return false }
        isSendingComment = true
        defer { isSendingComment = false }
        do {
            try await service.addComment(DiscussionComment(
                id: UUID().uuidString, discussionId: discussionID, roomId: roomID,
                authorId: userID, text: text, createdAt: .now
            ), actorID: userID)
            return true
        } catch { report(error); return false }
    }

    func deleteSelected(expectedID: String? = nil) async {
        guard let value = selectedDiscussion, expectedID == nil || expectedID == value.id else { return }
        await delete(value)
    }

    func deleteComment(_ comment: DiscussionComment) async -> Bool {
        guard canDeleteComment(comment) else { return false }
        isDeletingComment = true
        defer { isDeletingComment = false }
        do {
            try await service.deleteComment(comment, actorID: userID)
            return true
        } catch { report(error); return false }
    }

    private func canDeleteComment(_ comment: DiscussionComment) -> Bool {
        !isSendingComment && !isDeletingComment && !isDeleting && members[userID] != nil
            && comment.authorId == userID && comment.roomId == roomID
            && comment.discussionId == selectedID
            && visibleComments.contains(where: { $0.id == comment.id })
    }

    /// 신고 실패는 작성 시트에서 표시한다. 저장이 확인된 경우에만 접수 완료를 안내한다.
    func submitReport(reason: String, target: DiscussionReport.Target) async throws {
        let value = DiscussionReport(reporterId: userID, target: target, reason: reason)
        guard !isSubmittingReport, !isDeleting, value.isValid,
              members[userID] != nil, target.roomId == roomID, target.bookId == bookID,
              let discussion = selectedDiscussion, discussion.id == target.discussionId else {
            throw ReadingDiscussionError.invalidReport
        }
        switch target.kind {
        case .discussion:
            guard target.id == discussion.id, target.authorId == discussion.authorId else {
                throw ReadingDiscussionError.unavailable
            }
        case .comment:
            guard visibleComments.contains(where: {
                $0.id == target.id && $0.authorId == target.authorId && $0.discussionId == discussion.id
            }) else { throw ReadingDiscussionError.unavailable }
        }
        isSubmittingReport = true
        defer { isSubmittingReport = false }
        try await service.submitReport(value, actorID: userID)
    }

    func retryDeletion() async {
        guard let value = failedDeletion else { return }
        await delete(value)
    }

    private func delete(_ value: Discussion) async {
        guard !isDeleting, value.authorId == userID else { return }
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await service.delete(value, actorID: userID)
            failedDeletion = nil
            if selectedID == value.id { close() }
        } catch { failedDeletion = value; report(error) }
    }

    func clearError() { errorMessage = nil }

    private func report(_ error: Error) {
        // 서버가 반환한 권한 오류도 숨기지 않아, 저장되지 않았는데 저장된 것처럼 보이지 않게 한다.
        errorMessage = error.localizedDescription
    }
}
