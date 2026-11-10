import Foundation

/// 책 위 한 위치에 열린 대화. 방·책·작성자는 id로 연결하고 색상·닉네임은 복사하지 않는다.
nonisolated struct Discussion: Identifiable, Codable, Equatable {
    struct PollOption: Identifiable, Codable, Equatable {
        let id: String
        var text: String

        init(id: String = UUID().uuidString, text: String = "") {
            self.id = id
            self.text = text
        }
    }

    let id: String
    let roomId: String
    let bookId: String
    let authorId: String
    let editionID: String
    let pageKey: String
    let page: Int
    var x: Double
    var y: Double
    var title: String
    var body: String
    var options: [PollOption]
    /// 사용자 uid → 항목 id. 한 사람의 선택 변경은 같은 키의 값을 교체한다.
    var votes: [String: String]
    var commentCount: Int
    var lastCommentAt: Date?
    let createdAt: Date
    var updatedAt: Date
    /// 삭제 도중 새 댓글·투표가 생기지 않도록 먼저 잠근 뒤 관련 댓글과 함께 삭제한다.
    var isDeleting: Bool

    var hasVotes: Bool { !votes.isEmpty }
    var totalVotes: Int { votes.count }

    func voteCount(for optionID: String) -> Int {
        votes.values.filter { $0 == optionID }.count
    }

    func percentage(for optionID: String) -> Int {
        guard totalVotes > 0 else { return 0 }
        return Int((Double(voteCount(for: optionID)) / Double(totalVotes) * 100).rounded())
    }

    var isValid: Bool {
        let optionIDs = Set(options.map(\.id))
        return !id.isEmpty && !roomId.isEmpty && !bookId.isEmpty && !authorId.isEmpty
            && !editionID.isEmpty && !pageKey.isEmpty && page > 0
            && x.isFinite && y.isFinite && (0...1).contains(x) && (0...1).contains(y)
            && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (options.isEmpty || (2...8).contains(options.count))
            && optionIDs.count == options.count
            && options.allSatisfy { !$0.id.isEmpty && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            && votes.allSatisfy { !$0.key.isEmpty && optionIDs.contains($0.value) }
            && commentCount >= 0
    }
}

/// 댓글은 별도 문서로 저장해 댓글 수가 늘어도 대화 문서의 크기가 커지지 않게 한다.
nonisolated struct DiscussionComment: Identifiable, Codable, Equatable {
    let id: String
    let discussionId: String
    let roomId: String
    let authorId: String
    let text: String
    let createdAt: Date
}
