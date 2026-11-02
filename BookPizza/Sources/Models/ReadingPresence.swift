import Foundation

/// 책갈피와 분리된, 현재 읽기 화면의 임시 접속 상태. 기기·창마다 다른 id를 사용한다.
nonisolated struct ReadingPresence: Identifiable, Codable, Equatable {
    static let lifetime: TimeInterval = 60
    static let heartbeatInterval: TimeInterval = 20

    let id: String
    let roomId: String
    let bookId: String
    let userId: String
    let editionID: String
    let currentPage: Int
    let updatedAt: Date
    let activeUntil: Date

    var isValid: Bool {
        [id, roomId, bookId, userId, editionID].allSatisfy { !$0.isEmpty && $0.count <= 256 }
            && (1...5_000).contains(currentPage)
            && updatedAt.timeIntervalSince1970.isFinite && activeUntil.timeIntervalSince1970.isFinite
            && activeUntil > updatedAt && activeUntil.timeIntervalSince(updatedAt) <= 90
    }
}

nonisolated struct ReadingPresenceScope: Hashable {
    let roomID: String
    let bookID: String
    let editionID: String
    let pageCount: Int

    /// 여러 기기에서 같은 계정으로 읽으면 가장 최근 상태 하나만 표시한다.
    func activeReaders(from records: [ReadingPresence], now: Date) -> [ReadingPresence] {
        let matching = records.filter {
            $0.isValid && $0.roomId == roomID && $0.bookId == bookID && $0.editionID == editionID
                && $0.currentPage <= pageCount && $0.activeUntil > now
        }
        return Dictionary(grouping: matching, by: \.userId).compactMap { _, sessions in
            sessions.max { ($0.updatedAt, $0.id) < ($1.updatedAt, $1.id) }
        }.sorted { $0.userId < $1.userId }
    }
}
