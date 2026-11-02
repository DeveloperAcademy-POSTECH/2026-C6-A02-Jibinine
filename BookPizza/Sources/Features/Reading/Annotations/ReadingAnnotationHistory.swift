import Foundation

/// 현재 펼침에서 내가 한 작업만 메모리에 보관한다. 서버·UserDefaults에는 기록을 저장하지 않는다.
struct ReadingAnnotationHistory {
    struct Change {
        let id: String
        let before: Annotation?
        var after: Annotation?

        var hasChanges: Bool { !Self.sameContent(before, after) }

        private static func sameContent(_ lhs: Annotation?, _ rhs: Annotation?) -> Bool {
            guard let lhs, let rhs else { return lhs == nil && rhs == nil }
            // 서버 시각 확정과 로컬 저장 시각 차이는 사용자의 편집 작업이 아니다.
            return lhs.id == rhs.id && lhs.roomId == rhs.roomId && lhs.bookId == rhs.bookId
                && lhs.authorId == rhs.authorId && lhs.editionID == rhs.editionID && lhs.pageKey == rhs.pageKey
                && lhs.color == rhs.color && lhs.text == rhs.text && lhs.drawingData == rhs.drawingData
                && lhs.attachment == rhs.attachment && lhs.x == rhs.x && lhs.y == rhs.y
                && lhs.width == rhs.width && lhs.height == rhs.height && lhs.fontSize == rhs.fontSize
        }
    }

    private(set) var undoStack: [[Change]] = []
    private(set) var redoStack: [[Change]] = []
    private var group: [Change]?

    var canUndo: Bool { !undoStack.isEmpty || group?.contains(where: \.hasChanges) == true }
    var canRedo: Bool { !redoStack.isEmpty && group?.contains(where: \.hasChanges) != true }
    var referencedIDs: Set<String> {
        Set((undoStack + redoStack + [group ?? []]).flatMap { $0 }.map(\.id))
    }

    mutating func beginGroup() { endGroup(); group = [] }

    mutating func endGroup() {
        guard let changes = group else { return }
        group = nil
        append(changes)
    }

    mutating func record(_ change: Change) {
        guard change.hasChanges else { return }
        if var changes = group {
            if let index = changes.firstIndex(where: { $0.id == change.id }) {
                changes[index].after = change.after
            } else {
                changes.append(change)
            }
            group = changes
        } else {
            append([change])
        }
    }

    mutating func undo() -> [Change]? {
        endGroup()
        guard let changes = undoStack.popLast() else { return nil }
        redoStack.append(changes)
        return changes
    }

    mutating func redo() -> [Change]? {
        endGroup()
        guard let changes = redoStack.popLast() else { return nil }
        undoStack.append(changes)
        return changes
    }

    mutating func clear() { undoStack = []; redoStack = []; group = nil }

    private mutating func append(_ changes: [Change]) {
        let changes = changes.filter(\.hasChanges)
        guard !changes.isEmpty else { return }
        undoStack.append(changes)
        redoStack = []
    }
}
