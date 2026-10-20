import Combine
import Foundation

/// Xcode 프리뷰에서만 사용하는 메모·첨부 저장소. 실제 앱에서는 Firebase 구현을 주입한다.
/// 메모는 메모리에, 첨부는 임시 폴더에 보관하므로 앱의 영구 저장소가 아니다.
@MainActor
final class ReadingPreviewStore: AnnotationService, AnnotationMediaService {
    static var isRunning: Bool {
        ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
    }

    private let participant: Participant
    // 값이 바뀔 때마다 구독자에게 알려 프리뷰에서도 작성·수정 결과가 바로 표시되게 한다.
    private let documents = CurrentValueSubject<[String: Annotation], Never>([:])
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("reading-preview-\(UUID().uuidString)", isDirectory: true)
    private var files: [String: URL] = [:]

    init(participant: Participant) { self.participant = participant }

    deinit { try? FileManager.default.removeItem(at: directory) }

    func observeColors(roomID: String, viewerID: String,
                       onChange: @escaping @MainActor (Result<[String: ParticipantColor], Error>) -> Void) -> AnyCancellable {
        guard roomID == participant.roomId, viewerID == participant.userId else {
            onChange(.failure(AnnotationError.notOwner))
            return AnyCancellable {}
        }
        onChange(.success([participant.userId: participant.color]))
        return AnyCancellable {}
    }

    func observe(scope: AnnotationScope, viewerID: String,
                 onChange: @escaping @MainActor (Result<[Annotation], Error>) -> Void) -> AnyCancellable {
        guard scope.roomId == participant.roomId, viewerID == participant.userId else {
            onChange(.failure(AnnotationError.notOwner))
            return AnyCancellable {}
        }
        return documents.sink { values in
            onChange(.success(values.values.filter(scope.contains)))
        }
    }

    func create(_ annotation: Annotation, actorID: String) async throws {
        try validate(annotation, actorID: actorID)
        guard documents.value[annotation.id] == nil else { throw AnnotationError.invalidData }
        store(annotation)
    }

    func update(_ annotation: Annotation, actorID: String) async throws {
        try validate(annotation, actorID: actorID)
        guard let original = documents.value[annotation.id], original.authorId == actorID,
              original.bookId == annotation.bookId, original.editionID == annotation.editionID,
              original.pageKey == annotation.pageKey else { throw AnnotationError.invalidData }
        store(annotation)
    }

    func delete(_ annotation: Annotation, actorID: String) async throws {
        guard actorID == participant.userId, annotation.authorId == actorID,
              annotation.roomId == participant.roomId else { throw AnnotationError.notOwner }
        var values = documents.value
        values[annotation.id] = nil
        documents.send(values)
    }

    // 선택·녹음 화면이 원본 임시 파일을 정리해도 첨부가 남도록 별도 사본을 보관한다.
    func upload(_ file: AnnotationMediaFile, path: String) async throws {
        try validate(path: path)
        guard path.hasSuffix(file.kind == .image ? ".jpg" : ".m4a") else { throw AnnotationError.invalidData }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(file.kind == .image ? "jpg" : "m4a")
        try FileManager.default.copyItem(at: file.url, to: destination)
        if let previous = files[path] { try? FileManager.default.removeItem(at: previous) }
        files[path] = destination
    }

    func localFile(path: String) async throws -> URL {
        try validate(path: path)
        guard let url = files[path], FileManager.default.fileExists(atPath: url.path) else {
            throw AnnotationError.invalidData
        }
        return url
    }

    func delete(path: String) async throws {
        try validate(path: path)
        if let url = files[path] { try FileManager.default.removeItem(at: url) }
        files[path] = nil
    }

    private func validate(_ annotation: Annotation, actorID: String) throws {
        guard actorID == participant.userId, annotation.authorId == actorID,
              annotation.roomId == participant.roomId else { throw AnnotationError.notOwner }
        guard annotation.isValid else { throw AnnotationError.invalidData }
    }

    private func validate(path: String) throws {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 4, parts[0] == "annotation-media",
              parts[1] == participant.roomId, parts[2] == participant.userId,
              parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }),
              parts[3].hasSuffix(".jpg") || parts[3].hasSuffix(".m4a") else {
            throw AnnotationError.invalidData
        }
    }

    private func store(_ annotation: Annotation) {
        var values = documents.value
        values[annotation.id] = annotation
        documents.send(values)
    }
}
