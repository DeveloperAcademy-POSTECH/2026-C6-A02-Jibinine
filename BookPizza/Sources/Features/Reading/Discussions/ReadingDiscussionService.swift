import Combine
import Foundation

struct ReadingDiscussionMember: Equatable {
    let participant: Participant
    let user: AppUser?
}

enum ReadingDiscussionError: LocalizedError {
    case loginRequired, notParticipant, notOwner, invalidData, unavailable, pollLocked, invalidReport

    var errorDescription: String? {
        switch self {
        case .loginRequired: return String(localized: "로그인 정보를 확인해 주세요.")
        case .notParticipant: return String(localized: "이 방의 참여자만 대화에 참여할 수 있어요.")
        case .notOwner: return String(localized: "내가 만든 대화만 수정하거나 삭제할 수 있어요.")
        case .invalidData: return String(localized: "제목·내용과 투표 항목을 확인해 주세요.")
        case .unavailable: return String(localized: "삭제되었거나 열 수 없는 대화예요.")
        case .pollLocked: return String(localized: "투표가 시작되어 투표 항목을 변경할 수 없어요.")
        case .invalidReport: return String(localized: "다른 사람의 글·댓글에 신고 사유를 1~1000자로 입력해 주세요.")
        }
    }
}

@MainActor
protocol ReadingDiscussionService: AnyObject {
    func observe(scope: AnnotationScope, viewerID: String,
                 onChange: @escaping @MainActor (Result<[Discussion], Error>) -> Void) -> AnyCancellable
    func observeMembers(roomID: String, viewerID: String,
                        onChange: @escaping @MainActor (Result<[String: ReadingDiscussionMember], Error>) -> Void) -> AnyCancellable
    func observeComments(discussionID: String, roomID: String, viewerID: String,
                         onChange: @escaping @MainActor (Result<[DiscussionComment], Error>) -> Void) -> AnyCancellable
    func create(_ discussion: Discussion, actorID: String) async throws
    func update(_ discussion: Discussion, actorID: String) async throws
    func move(_ discussion: Discussion, x: Double, y: Double, actorID: String) async throws
    func delete(_ discussion: Discussion, actorID: String) async throws
    func vote(in discussion: Discussion, optionID: String, actorID: String) async throws
    func addComment(_ comment: DiscussionComment, actorID: String) async throws
    func deleteComment(_ comment: DiscussionComment, actorID: String) async throws
    func submitReport(_ report: DiscussionReport, actorID: String) async throws
}
