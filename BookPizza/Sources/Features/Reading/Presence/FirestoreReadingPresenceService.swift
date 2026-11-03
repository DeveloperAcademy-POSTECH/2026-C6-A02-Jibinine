import Combine
import FirebaseAuth
import FirebaseFirestore
import Foundation

@MainActor
final class FirestoreReadingPresenceService: ReadingPresenceService {
    private enum PresenceError: Error { case invalidSession }
    private var database: Firestore { Firestore.firestore() }

    func observe(scope: ReadingPresenceScope, viewerID: String,
                 onChange: @escaping @MainActor (Result<[ReadingPresence], Error>) -> Void) -> AnyCancellable {
        guard Auth.auth().currentUser?.uid == viewerID else {
            onChange(.failure(PresenceError.invalidSession))
            return AnyCancellable {}
        }
        let listener = database.collection("readingPresence")
            .whereField("roomId", isEqualTo: scope.roomID)
            .addSnapshotListener { snapshot, error in
                Task { @MainActor in
                    guard Auth.auth().currentUser?.uid == viewerID else {
                        onChange(.failure(PresenceError.invalidSession))
                        return
                    }
                    if let error { onChange(.failure(error)); return }
                    let records = (snapshot?.documents ?? []).compactMap { document -> ReadingPresence? in
                        guard let value = try? document.data(as: ReadingPresence.self, with: .estimate),
                              value.id == document.documentID else { return nil }
                        return value
                    }
                    onChange(.success(records))
                }
            }
        return AnyCancellable { listener.remove() }
    }

    func publish(_ presence: ReadingPresence) async throws {
        guard Auth.auth().currentUser?.uid == presence.userId, presence.isValid else {
            throw PresenceError.invalidSession
        }
        var data = try Firestore.Encoder().encode(presence)
        data["updatedAt"] = FieldValue.serverTimestamp()
        // activeUntil은 생성 시각을 유지해, 오래된 오프라인 쓰기가 나중에 접속을 되살리지 못하게 한다.
        try await database.collection("readingPresence").document(presence.id).setData(data)
    }

    func remove(id: String, userID: String) {
        guard Auth.auth().currentUser?.uid == userID else { return }
        database.collection("readingPresence").document(id).delete()
    }
}
