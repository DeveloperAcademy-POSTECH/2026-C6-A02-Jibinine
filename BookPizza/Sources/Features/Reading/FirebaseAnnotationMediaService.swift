import CryptoKit
import FirebaseAuth
import FirebaseCore
import FirebaseStorage
import Foundation

@MainActor
final class FirebaseAnnotationMediaService: AnnotationMediaService {
    private let userID: String
    private var downloads: [String: Task<URL, Error>] = [:]
    private let maximumFileSize: Int64 = 50 * 1024 * 1024

    init(userID: String) { self.userID = userID }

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

    private func validate(path: String, owned: Bool) throws {
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        guard components.count == 4, components[0] == "annotation-media",
              components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }),
              !owned || components[2] == userID,
              ["jpg", "m4a"].contains((path as NSString).pathExtension) else { throw AnnotationError.invalidData }
    }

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
