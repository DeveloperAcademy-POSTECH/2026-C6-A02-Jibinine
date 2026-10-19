import Foundation

/// 사진 선택·녹음을 시작한 순간의 방·페이지·좌표. 비동기 작업 중 페이지가 바뀌어도 유지한다.
struct AnnotationPlacement: Identifiable {
    let id = UUID().uuidString
    let scope: AnnotationScope
    let pageKey: String
    let x: Double
    let y: Double
    let kind: AnnotationAttachment.Kind
}

/// 첨부할 로컬 파일과 종류·재생 시간·이미지 비율을 함께 전달한다.
nonisolated struct AnnotationMediaFile: Sendable {
    let url: URL
    let kind: AnnotationAttachment.Kind
    var duration: Double? = nil
    var aspectRatio: Double? = nil

    // 앱의 reading- 임시 파일만 지운다. 원본 사진이나 캐시 파일까지 지우지 않도록 제한한다.
    func removeTemporaryFile() {
        guard url.deletingLastPathComponent().standardizedFileURL == FileManager.default.temporaryDirectory.standardizedFileURL,
              url.lastPathComponent.hasPrefix("reading-") else { return }
        try? FileManager.default.removeItem(at: url)
    }
}

/// 메모 문서와 별도로, 이미지·음성 파일 자체의 업로드·다운로드·삭제를 담당한다.
@MainActor
protocol AnnotationMediaService: AnyObject {
    func upload(_ file: AnnotationMediaFile, path: String) async throws
    func localFile(path: String) async throws -> URL
    func delete(path: String) async throws
}
