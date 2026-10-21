//
//  MockBookDocumentService.swift
//  BookPizza
//

import Foundation

/// Xcode Preview와 테스트에서 로컬 EPUB 파일을 제공한다.
/// 기본 샘플 대신 명시적인 URL을 주입해 다른 파일도 검증할 수 있다.
nonisolated struct MockBookDocumentService: BookDocumentService {
    private let documentURL: URL?
    private let maximumFileSize = 200 * 1024 * 1024

    init(documentURL: URL? = Bundle.main.url(forResource: "Sample", withExtension: "epub")) {
        self.documentURL = documentURL
    }

    func localEPUB(for _: Book) async throws -> URL {
        guard let documentURL else { throw BookDocumentError.unavailable }
        guard documentURL.isFileURL,
              documentURL.pathExtension.lowercased() == "epub" else {
            throw BookDocumentError.invalidFile
        }

        let values = try documentURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true, let fileSize = values.fileSize, fileSize > 0 else {
            throw BookDocumentError.invalidFile
        }
        guard fileSize <= maximumFileSize else { throw BookDocumentError.fileTooLarge }
        return documentURL
    }
}
