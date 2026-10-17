import Combine
import Foundation

/// Preview/로컬 검증용. 같은 인스턴스를 주입한 리더끼리는 변경을 즉시 공유한다.
@MainActor
final class MockAnnotationService: AnnotationService {
    private struct Observer {
        let scope: AnnotationScope
        let callback: @MainActor (Result<[Annotation], Error>) -> Void
    }
    private var annotations: [String: Annotation]
    private var observers: [UUID: Observer] = [:]
    private struct ColorObserver {
        let roomID: String
        let callback: @MainActor (Result<[String: ParticipantColor], Error>) -> Void
    }
    private var colors: [String: [String: ParticipantColor]] = [:]
    private var colorObservers: [UUID: ColorObserver] = [:]

    init(annotations: [Annotation] = [], participants: [Participant] = []) {
        self.annotations = Dictionary(uniqueKeysWithValues: annotations.map { ($0.id, $0) })
        for participant in participants {
            colors[participant.roomId, default: [:]][participant.userId] = participant.color
        }
    }

    func observeColors(roomID: String, viewerID: String,
                       onChange: @escaping @MainActor (Result<[String: ParticipantColor], Error>) -> Void) -> AnyCancellable {
        let id = UUID()
        colorObservers[id] = ColorObserver(roomID: roomID, callback: onChange)
        onChange(.success(colors[roomID] ?? [:]))
        return AnyCancellable { [weak self] in
            Task { @MainActor in self?.colorObservers[id] = nil }
        }
    }

    /// Mock 화면/테스트에서 색상 변경을 재현한다. 실제 서비스에서는 RoomService.updateColor를 사용한다.
    func setParticipantColor(roomID: String, userID: String, color: ParticipantColor) {
        colors[roomID, default: [:]][userID] = color
        for observer in Array(colorObservers.values) where observer.roomID == roomID {
            observer.callback(.success(colors[roomID] ?? [:]))
        }
    }

    func observe(scope: AnnotationScope, viewerID: String,
                 onChange: @escaping @MainActor (Result<[Annotation], Error>) -> Void) -> AnyCancellable {
        let id = UUID()
        observers[id] = Observer(scope: scope, callback: onChange)
        publish()
        return AnyCancellable { [weak self] in
            Task { @MainActor in self?.observers[id] = nil }
        }
    }

    func create(_ annotation: Annotation, actorID: String) async throws {
        try validate(annotation, actorID: actorID)
        guard annotations[annotation.id] == nil else { throw AnnotationError.invalidData }
        annotations[annotation.id] = annotation
        publish()
    }

    func update(_ annotation: Annotation, actorID: String) async throws {
        try validate(annotation, actorID: actorID)
        guard let old = annotations[annotation.id] else { throw AnnotationError.missingDocument }
        guard old.authorId == actorID else { throw AnnotationError.notOwner }
        guard old.roomId == annotation.roomId, old.bookId == annotation.bookId,
              old.editionID == annotation.editionID, old.pageKey == annotation.pageKey,
              old.color == annotation.color, old.createdAt == annotation.createdAt else {
            throw AnnotationError.invalidData
        }
        annotations[annotation.id] = annotation
        publish()
    }

    func delete(_ annotation: Annotation, actorID: String) async throws {
        guard annotation.authorId == actorID else { throw AnnotationError.notOwner }
        if let old = annotations[annotation.id], old.authorId != actorID { throw AnnotationError.notOwner }
        annotations[annotation.id] = nil
        publish()
    }

    private func validate(_ annotation: Annotation, actorID: String) throws {
        guard annotation.authorId == actorID else { throw AnnotationError.notOwner }
        guard annotation.isValid else { throw AnnotationError.invalidData }
    }

    private func publish() {
        // 콜백에서 구독을 변경해도 반복에 영향이 없도록 스냅샷을 사용한다.
        for observer in Array(observers.values) {
            observer.callback(.success(annotations.values.filter(observer.scope.contains)))
        }
    }
}
