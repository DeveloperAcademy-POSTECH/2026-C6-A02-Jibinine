import Foundation

struct AnnotationPlacement: Identifiable {
    let id = UUID().uuidString
    let scope: AnnotationScope
    let pageKey: String
    let x: Double
    let y: Double
    let kind: AnnotationAttachment.Kind
}

nonisolated struct AnnotationMediaFile: Sendable {
    let url: URL
    let kind: AnnotationAttachment.Kind
    var duration: Double? = nil
    var aspectRatio: Double? = nil

    func removeTemporaryFile() {
        guard url.deletingLastPathComponent().standardizedFileURL == FileManager.default.temporaryDirectory.standardizedFileURL,
              url.lastPathComponent.hasPrefix("reading-") else { return }
        try? FileManager.default.removeItem(at: url)
    }
}

@MainActor
protocol AnnotationMediaService: AnyObject {
    func upload(_ file: AnnotationMediaFile, path: String) async throws
    func localFile(path: String) async throws -> URL
    func delete(path: String) async throws
}
