import Combine
import Foundation

@MainActor
final class ReadingPresenceViewModel: ObservableObject {
    @Published private(set) var activeReaders: [ReadingPresence] = []
    @Published private(set) var errorMessage: String?

    private let service: any ReadingPresenceService
    private var scope: ReadingPresenceScope?
    private var userID: String?
    private var sessionID: String?
    private var currentPage = 1
    private var records: [ReadingPresence] = []
    private var subscription: AnyCancellable?
    private var clockTask: Task<Void, Never>?
    private var pageTask: Task<Void, Never>?
    private var writer: Task<Void, Never>?
    private var needsPublish = false

    init(service: any ReadingPresenceService) { self.service = service }

    func start(scope: ReadingPresenceScope, userID: String, page: Int) {
        guard self.scope != scope || self.userID != userID || sessionID == nil else {
            updatePage(page)
            return
        }
        stop()
        guard !userID.isEmpty, !scope.roomID.isEmpty, !scope.bookID.isEmpty, !scope.editionID.isEmpty,
              (1...5_000).contains(scope.pageCount) else { return }
        self.scope = scope
        self.userID = userID
        let sessionID = UUID().uuidString
        self.sessionID = sessionID
        currentPage = min(max(page, 1), scope.pageCount)
        subscription = service.observe(scope: scope, viewerID: userID) { [weak self] result in
            guard let self, self.sessionID == sessionID else { return }
            switch result {
            case .success(let values): self.records = values; self.refresh()
            case .failure:
                self.records = []
                self.refresh()
                self.errorMessage = String(localized: "현재 읽는 중인 참여자를 불러오지 못했어요.")
            }
        }
        requestPublication()
        clockTask = Task { @MainActor [weak self] in
            var elapsed: TimeInterval = 0
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
                guard self?.sessionID == sessionID else { return }
                // 만료 시 서버 변경이 없어도 화면에서 지운다. 네트워크 재조회는 하지 않는다.
                self?.refresh()
                elapsed += 5
                if elapsed >= ReadingPresence.heartbeatInterval {
                    elapsed = 0
                    self?.requestPublication()
                }
            }
        }
    }

    func updatePage(_ page: Int) {
        guard let scope, sessionID != nil, (1...scope.pageCount).contains(page), page != currentPage else { return }
        currentPage = page
        pageTask?.cancel()
        pageTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            guard !Task.isCancelled else { return }
            self?.requestPublication()
        }
    }

    func stop() {
        let previousID = sessionID
        let previousUser = userID
        sessionID = nil
        scope = nil
        userID = nil
        subscription = nil
        clockTask?.cancel(); clockTask = nil
        pageTask?.cancel(); pageTask = nil
        writer?.cancel(); writer = nil
        needsPublish = false
        records = []
        activeReaders = []
        errorMessage = nil
        if let previousID, let previousUser { service.remove(id: previousID, userID: previousUser) }
    }

    private func refresh() {
        let values = scope?.activeReaders(from: records, now: .now) ?? []
        if values != activeReaders { activeReaders = values }
    }

    private func takePublication(for sessionID: String) -> ReadingPresence? {
        guard self.sessionID == sessionID, needsPublish, let scope, let userID else { return nil }
        needsPublish = false
        let now = Date.now
        return ReadingPresence(id: sessionID, roomId: scope.roomID, bookId: scope.bookID, userId: userID,
                               editionID: scope.editionID, currentPage: currentPage, updatedAt: now,
                               activeUntil: now.addingTimeInterval(ReadingPresence.lifetime))
    }

    private func requestPublication() {
        guard let sessionID else { return }
        needsPublish = true
        guard writer == nil else { return }
        let service = service
        writer = Task { @MainActor [weak self] in
            // 서버 응답 전에는 다음 쓰기를 쌓지 않고, 가장 최근 쪽수만 이어서 보낸다.
            while !Task.isCancelled, let value = self?.takePublication(for: sessionID) {
                do {
                    try await service.publish(value)
                    if self?.sessionID == sessionID { self?.errorMessage = nil }
                } catch {
                    if self?.sessionID == sessionID { self?.errorMessage = String(localized: "독서 중 상태를 알리지 못했어요.") }
                }
            }
            if self?.sessionID == sessionID { self?.writer = nil }
        }
    }
}
