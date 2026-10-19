import CryptoKit
import FirebaseAuth
import FirebaseCore
import FirebaseStorage
import Foundation

/// 사진·음성 파일은 Firebase Storage에, 내려받은 사본은 기기의 캐시 폴더에 보관한다.
/// 메모 문서에는 이 서비스가 사용하는 Storage 경로만 기록한다.
@MainActor
final class FirebaseAnnotationMediaService: AnnotationMediaService {
    private let userID: String
    private var downloads: [String: Task<URL, Error>] = [:]
    private let maximumFileSize: Int64 = 50 * 1024 * 1024

    init(userID: String) { self.userID = userID }

    /// 내 경로에 파일을 업로드한다. 올린 직후 다시 내려받지 않도록 캐시에도 사본을 남긴다.
    func upload(_ file: AnnotationMediaFile, path: String) async throws {
        try requireUser()
        try validate(path: path, owned: true)
        let size = try file.url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size > 0, Int64(size) <= maximumFileSize else { throw AnnotationError.invalidData }
        let metadata = StorageMetadata()
        metadata.contentType = file.kind == .image ? "image/jpeg" : "audio/mp4"
        let reference = try storage().reference(withPath: path)
        _ = try await reference.putFileAsync(from: file.url, metadata: metadata)
        let cached = try cacheURL(path: path)
        if !FileManager.default.fileExists(atPath: cached.path) {
            try? FileManager.default.copyItem(at: file.url, to: cached)
        }
    }

    /// 캐시가 있으면 재사용하고, 같은 파일의 다운로드가 진행 중이면 그 결과를 함께 기다린다.
    func localFile(path: String) async throws -> URL {
        try requireUser()
        try validate(path: path, owned: false)
        let destination = try cacheURL(path: path)
        if FileManager.default.fileExists(atPath: destination.path) { return destination }
        if let task = downloads[path] { return try await task.value }
        let task = Task { @MainActor [self] in
            let reference = try storage().reference(withPath: path)
            let metadata = try await reference.getMetadata()
            guard metadata.size > 0, metadata.size <= maximumFileSize else { throw AnnotationError.invalidData }
            let temporary = destination.appendingPathExtension(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: temporary) }
            _ = try await reference.writeAsync(toFile: temporary)
            try requireUser()
            if !FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.moveItem(at: temporary, to: destination)
            }
            return destination
        }
        downloads[path] = task
        defer { downloads[path] = nil }
        return try await task.value
    }

    /// 서버 파일과 캐시를 함께 지운다. 이미 서버에서 지워진 파일은 삭제 완료로 처리한다.
    func delete(path: String) async throws {
        try requireUser()
        try validate(path: path, owned: true)
        do { try await storage().reference(withPath: path).delete() }
        catch {
            guard (error as NSError).code == StorageErrorCode.objectNotFound.rawValue else { throw error }
        }
        if let cached = try? cacheURL(path: path) { try? FileManager.default.removeItem(at: cached) }
    }

    private func requireUser() throws {
        guard !userID.isEmpty, Auth.auth().currentUser?.uid == userID else { throw AnnotationError.loginRequired }
    }

    private func storage() throws -> Storage {
        guard let bucket = FirebaseApp.app()?.options.storageBucket, !bucket.isEmpty else {
            throw AnnotationError.invalidData
        }
        return Storage.storage()
    }

    // 경로 형식과 내 파일 여부를 확인한다. 실제 방 접근 권한은 Storage 보안 규칙에서 검사해야 한다.
    private func validate(path: String, owned: Bool) throws {
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        guard components.count == 4, components[0] == "annotation-media",
              components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }),
              !owned || components[2] == userID,
              ["jpg", "m4a"].contains((path as NSString).pathExtension) else { throw AnnotationError.invalidData }
    }

    /// 프로젝트·계정·경로를 합친 해시로 캐시 이름을 만들어 계정 사이의 파일 이름 충돌을 피한다.
    private func cacheURL(path: String) throws -> URL {
        let directory = try FileManager.default.url(for: .cachesDirectory, in: .userDomainMask,
                                                    appropriateFor: nil, create: true)
            .appendingPathComponent("ReadingMedia", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let project = FirebaseApp.app()?.options.projectID ?? ""
        let key = SHA256.hash(data: Data("\(project):\(userID):\(path)".utf8))
            .map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(key).appendingPathExtension((path as NSString).pathExtension)
    }
}
