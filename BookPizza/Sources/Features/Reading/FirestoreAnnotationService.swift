import Combine
import FirebaseAuth
import FirebaseFirestore
import Foundation

@MainActor
final class FirestoreAnnotationService: AnnotationService {
    private var database: Firestore { Firestore.firestore() }
    private var annotations: CollectionReference { database.collection("annotations") }

    func observeColors(roomID: String, viewerID: String,
                       onChange: @escaping @MainActor (Result<[String: ParticipantColor], Error>) -> Void) -> AnyCancellable {
        do { try requireUser(viewerID) }
        catch {
            onChange(.failure(error))
            return AnyCancellable {}
        }
        let listener = database.collection("participants")
            .whereField("roomId", isEqualTo: roomID)
            .addSnapshotListener { snapshot, error in
                Task { @MainActor in
                    if let error { onChange(.failure(error)); return }
                    guard Auth.auth().currentUser?.uid == viewerID else {
                        onChange(.failure(AnnotationError.loginRequired)); return
                    }
                    do {
                        var colors: [String: ParticipantColor] = [:]
                        for document in snapshot?.documents ?? [] {
                            let participant = try document.data(as: Participant.self)
                            guard participant.roomId == roomID,
                                  participant.id == document.documentID else { continue }
                            colors[participant.userId] = participant.color
                        }
                        onChange(.success(colors))
                    } catch { onChange(.failure(error)) }
                }
            }
        return AnyCancellable { listener.remove() }
    }

    func observe(scope: AnnotationScope, viewerID: String,
                 onChange: @escaping @MainActor (Result<[Annotation], Error>) -> Void) -> AnyCancellable {
        do { try requireUser(viewerID) }
        catch {
            onChange(.failure(error))
            return AnyCancellable {}
        }
        guard !scope.pageKeys.isEmpty, scope.pageKeys.count <= 2 else {
            onChange(.failure(AnnotationError.invalidData))
            return AnyCancellable {}
        }
        let listener = annotations
            .whereField("roomId", isEqualTo: scope.roomId)
            .whereField("pageKey", in: scope.pageKeys)
            .addSnapshotListener { snapshot, error in
                Task { @MainActor in
                    if let error { onChange(.failure(error)); return }
                    guard Auth.auth().currentUser?.uid == viewerID else {
                        onChange(.failure(AnnotationError.loginRequired)); return
                    }
                    do {
                        let values = try (snapshot?.documents ?? []).map {
                            // 로컬 쓰기의 serverTimestamp도 추정 시각으로 읽는다.
                            try $0.data(as: Annotation.self, with: .estimate)
                        }
                        onChange(.success(values.filter { scope.contains($0) && $0.isValid }))
                    } catch { onChange(.failure(error)) }
                }
            }
        return AnyCancellable { listener.remove() }
    }

    func create(_ annotation: Annotation, actorID: String) async throws {
        try validate(annotation, actorID: actorID)
        var data = try Firestore.Encoder().encode(annotation)
        data["createdAt"] = FieldValue.serverTimestamp()
        data["updatedAt"] = FieldValue.serverTimestamp()
        try await reference(annotation).setData(data)
    }

    func update(_ annotation: Annotation, actorID: String) async throws {
        try validate(annotation, actorID: actorID)
        // 삭제된 메모를 재생성하지 않도록 setData(merge:) 대신 updateData를 사용한다.
        var data: [String: Any] = [
            "text": annotation.text, "x": annotation.x, "y": annotation.y,
            "width": annotation.width, "height": annotation.height,
            "fontSize": annotation.fontSize, "updatedAt": FieldValue.serverTimestamp()
        ]
        if let drawingData = annotation.drawingData { data["drawingData"] = drawingData }
        try await reference(annotation).updateData(data)
    }

    func delete(_ annotation: Annotation, actorID: String) async throws {
        try requireUser(actorID)
        guard annotation.authorId == actorID else { throw AnnotationError.notOwner }
        try await reference(annotation).delete()
    }

    private func requireUser(_ id: String) throws {
        guard !id.isEmpty, Auth.auth().currentUser?.uid == id else { throw AnnotationError.loginRequired }
    }

    private func validate(_ annotation: Annotation, actorID: String) throws {
        try requireUser(actorID)
        guard annotation.authorId == actorID else { throw AnnotationError.notOwner }
        guard annotation.isValid else { throw AnnotationError.invalidData }
    }

    private func reference(_ annotation: Annotation) -> DocumentReference {
        annotations.document(annotation.id)
    }
}
