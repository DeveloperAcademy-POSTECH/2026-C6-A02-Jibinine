import Foundation

nonisolated struct AnnotationAttachment: Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable { case image, audio }

    let kind: Kind
    let storagePath: String
    let duration: Double?

    static func path(roomId: String, authorId: String, annotationId: String, kind: Kind) -> String {
        "annotation-media/\(roomId)/\(authorId)/\(annotationId).\(kind == .image ? "jpg" : "m4a")"
    }
}

nonisolated struct Annotation: Identifiable, Codable, Hashable {
    static let textFontSizeRange = 12.0...36.0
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
    var attachment: AnnotationAttachment? = nil
    var isDrawing: Bool { drawingData != nil }
    var isText: Bool { drawingData == nil && attachment == nil }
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
        if let attachment {
            let validIDs = [id, roomId, authorId].allSatisfy { !$0.isEmpty && !$0.contains("/") }
            let validDuration = attachment.kind == .audio
                ? attachment.duration.map { $0.isFinite && $0 > 0 } == true
                : attachment.duration == nil
            contentIsValid = drawingData == nil && text.isEmpty && validIDs && validDuration
                && attachment.storagePath == AnnotationAttachment.path(
                    roomId: roomId, authorId: authorId, annotationId: id, kind: attachment.kind
                )
        } else if let drawingData {
            contentIsValid = text.isEmpty && !drawingData.isEmpty && drawingData.count <= 512 * 1024
        } else {
            contentIsValid = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && text.count <= 2000
        }
        return [id, roomId, bookId, authorId, editionID, pageKey].allSatisfy { !$0.isEmpty }
            && contentIsValid && numbers.allSatisfy(\.isFinite)
            && x >= 0 && y >= 0 && width >= 0.2 && height >= 0.075
            && x + width <= 1.000001 && y + height <= 1.000001
            && Self.textFontSizeRange.contains(fontSize)
    }
}
