import Combine
import Foundation

@MainActor
protocol ReadingPresenceService: AnyObject {
    func observe(scope: ReadingPresenceScope, viewerID: String,
                 onChange: @escaping @MainActor (Result<[ReadingPresence], Error>) -> Void) -> AnyCancellable
    func publish(_ presence: ReadingPresence) async throws
    func remove(id: String, userID: String)
}
