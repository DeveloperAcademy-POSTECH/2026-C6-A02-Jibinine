import Combine
import CryptoKit
import Foundation

/// 메모를 조회할 범위. 같은 방·책·판본에서 현재 보이는 쪽만 포함한다.
struct AnnotationScope: Hashable {
    let roomId: String
    let bookId: String
    let editionID: String
    let pageKeys: [String]

    func contains(_ annotation: Annotation) -> Bool {
        annotation.roomId == roomId && annotation.bookId == bookId
            && annotation.editionID == editionID && pageKeys.contains(annotation.pageKey)
    }

    /// 기기 화면 크기가 아닌 판본과 본문 위치로 페이지의 고유 키를 만든다.
    static func pageKey(editionID: String, href: String, column: Int) -> String {
        let value = "\(editionID.utf8.count):\(editionID)\(href.utf8.count):\(href):\(column)"
        return SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

enum AnnotationError: LocalizedError {
    case loginRequired, notOwner, invalidData

    var errorDescription: String? {
        switch self {
        case .loginRequired: return String(localized: "로그인 정보를 확인해 주세요.")
        case .notOwner: return String(localized: "내가 작성한 메모만 수정하거나 삭제할 수 있어요.")
        case .invalidData: return String(localized: "메모 내용과 위치를 확인해 주세요.")
        }
    }
}

/// 화면이 Firebase 구현에 직접 의존하지 않도록 메모 조회·저장의 공통 약속을 정의한다.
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
