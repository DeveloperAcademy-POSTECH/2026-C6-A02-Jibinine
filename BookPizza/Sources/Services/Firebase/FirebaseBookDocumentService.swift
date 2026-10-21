//
//  FirebaseBookDocumentService.swift
//  BookPizza
//

import CryptoKit
import FirebaseCore
import FirebaseStorage
import Foundation

/// Firebase Storage의 EPUB 원본을 기기 캐시에 받아 리더에 제공한다.
actor FirebaseBookDocumentService: BookDocumentService {
    private var downloads: [String: Task<URL, Error>] = [:]
    private let maximumFileSize: Int64 = 200 * 1024 * 1024

    func localEPUB(for book: Book) async throws -> URL {
        guard let path = book.epubStoragePath, !path.isEmpty else {
            throw BookDocumentError.missingStoragePath
        }
        try validate(path: path, bookID: book.id)

        let destination = try cacheURL(path: path)
        if try isValidLocalEPUB(at: destination) { return destination }
        try? FileManager.default.removeItem(at: destination)

        if let task = downloads[path] { return try await task.value }

        let task = Task { [self] in
            let reference = try storage().reference(withPath: path)
            let metadata: StorageMetadata
            do {
                metadata = try await reference.getMetadata()
            } catch {
                throw BookDocumentError.unavailable
            }

            guard metadata.size > 0 else { throw BookDocumentError.invalidFile }
            guard metadata.size <= maximumFileSize else { throw BookDocumentError.fileTooLarge }

            let temporary = destination
                .deletingPathExtension()
                .appendingPathExtension("\(UUID().uuidString).download")
            defer { try? FileManager.default.removeItem(at: temporary) }

            do {
                _ = try await reference.writeAsync(toFile: temporary)
            } catch {
                throw BookDocumentError.unavailable
            }

            guard try isValidLocalEPUB(at: temporary) else {
                throw BookDocumentError.invalidFile
            }
            try FileManager.default.moveItem(at: temporary, to: destination)
            return destination
        }

        downloads[path] = task
        defer { downloads[path] = nil }
        return try await task.value
    }

    private func storage() throws -> Storage {
        guard let bucket = FirebaseApp.app()?.options.storageBucket, !bucket.isEmpty else {
            throw BookDocumentError.unavailable
        }
        return Storage.storage()
    }

    /// 책 ID와 Storage 경로가 일치하는 정해진 EPUB 경로만 허용한다.
    private func validate(path: String, bookID: Book.ID) throws {
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        guard components.count == 3,
              components[0] == "books",
              components[1] == Substring(bookID),
              components[2] == "content.epub",
              components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else {
            throw BookDocumentError.invalidStoragePath
        }
    }

    private func cacheURL(path: String) throws -> URL {
        let directory = try FileManager.default.url(
            for: .cachesDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ).appendingPathComponent("BookDocuments", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let projectID = FirebaseApp.app()?.options.projectID ?? ""
        let key = SHA256.hash(data: Data("\(projectID):\(path)".utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        return directory.appendingPathComponent(key).appendingPathExtension("epub")
    }

    /// 캐시와 새로 받은 파일의 크기와 ZIP 시그니처를 확인한다.
    private func isValidLocalEPUB(at url: URL) throws -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true, let fileSize = values.fileSize, fileSize > 0 else {
            return false
        }
        guard Int64(fileSize) <= maximumFileSize else { throw BookDocumentError.fileTooLarge }

        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let signature = try handle.read(upToCount: 4)
        return signature == Data([0x50, 0x4B, 0x03, 0x04])
    }
}
