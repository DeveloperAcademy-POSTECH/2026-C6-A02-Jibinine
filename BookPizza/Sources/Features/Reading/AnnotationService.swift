import Combine
import CryptoKit
import Foundation

struct AnnotationScope: Hashable {
    let roomId: String
    let bookId: String
    let editionID: String
    let pageKeys: [String]

    func contains(_ annotation: Annotation) -> Bool {
        annotation.roomId == roomId && annotation.bookId == bookId
            && annotation.editionID == editionID && pageKeys.contains(annotation.pageKey)
    }

    static func pageKey(editionID: String, href: String, column: Int) -> String {
        let value = "\(editionID.utf8.count):\(editionID)\(href.utf8.count):\(href):\(column)"
        return SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

enum AnnotationError: LocalizedError {
    case loginRequired, notOwner, invalidData, missingDocument

    var errorDescription: String? {
        switch self {
        case .loginRequired: return "메모를 공유하려면 로그인한 사용자와 현재 방의 참여자 정보가 일치해야 해요."
        case .notOwner: return "내가 작성한 메모만 수정하거나 삭제할 수 있어요."
        case .invalidData: return "메모 내용과 위치를 확인해 주세요. 내용은 2,000자까지 입력할 수 있어요."
        case .missingDocument: return "이미 삭제된 메모예요."
        }
    }
}

@MainActor
protocol AnnotationService: AnyObject {
    /// 메모 문서를 일괄 수정하지 않고 작성자의 현재 방 색상을 공유한다.
    func observeColors(roomID: String, viewerID: String,
                       onChange: @escaping @MainActor (Result<[String: ParticipantColor], Error>) -> Void) -> AnyCancellable
    /// 현재 펼침(세로 1쪽 / 가로 2쪽)만 구독한다. 반환값 해제 시 구독도 종료된다.
    func observe(scope: AnnotationScope, viewerID: String,
                 onChange: @escaping @MainActor (Result<[Annotation], Error>) -> Void) -> AnyCancellable
    func create(_ annotation: Annotation, actorID: String) async throws
    func update(_ annotation: Annotation, actorID: String) async throws
    func delete(_ annotation: Annotation, actorID: String) async throws
}
