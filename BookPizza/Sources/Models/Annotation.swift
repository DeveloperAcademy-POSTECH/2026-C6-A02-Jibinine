import Foundation

/// 방에서 공유하는 텍스트 또는 펜 필기.
nonisolated struct Annotation: Identifiable, Codable, Hashable {
    let id: String
    let roomId: String
    let bookId: String
    let authorId: String
    /// 같은 EPUB 원본 + 페이지 분할 설정에만 메모를 표시한다.
    let editionID: String
    let pageKey: String
    /// 참여자 정보가 없는 경우(예: 방 나가기)의 대체 색.
    /// 화면에서는 authorId로 조회한 Participant의 현재 색을 우선 사용한다.
    let color: ParticipantColor
    var text: String
    var drawingData: Data? = nil
    var isDrawing: Bool { drawingData != nil }
    /// 기준 페이지 안에서의 비율(0...1). 회전이나 화면상의 배율과 무관하다.
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var fontSize: Double
    let createdAt: Date
    var updatedAt: Date

    var isValid: Bool {
        let numbers = [x, y, width, height, fontSize]
        let contentIsValid: Bool
        if let drawingData {
            contentIsValid = text.isEmpty && !drawingData.isEmpty && drawingData.count <= 512 * 1024
        } else {
            contentIsValid = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && text.count <= 2000
        }
        return [id, roomId, bookId, authorId, editionID, pageKey].allSatisfy { !$0.isEmpty }
            && contentIsValid && numbers.allSatisfy(\.isFinite)
            && x >= 0 && y >= 0 && width >= 0.2 && height >= 0.075
            && x + width <= 1.000001 && y + height <= 1.000001
            && (12...36).contains(fontSize)
    }
}
