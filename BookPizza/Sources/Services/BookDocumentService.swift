//
//  BookDocumentService.swift
//  BookPizza
//

import Foundation

/// 책의 EPUB 원본을 리더가 읽을 수 있는 로컬 파일로 준비한다.
/// 실제 앱은 Firebase Storage, 프리뷰와 테스트는 로컬 파일 구현을 주입한다.
nonisolated protocol BookDocumentService: Sendable { //함수가 아니라 프로토콜로 한 이유? -->
    func localEPUB(for book: Book) async throws -> URL
}

/// EPUB 파일을 준비하는 단계에서 화면에 안내할 수 있는 공통 오류
nonisolated enum BookDocumentError: LocalizedError, Equatable {
    case missingStoragePath
    case invalidStoragePath
    case invalidFile
    case fileTooLarge
    case unavailable

    var errorDescription: String? {
        switch self {
        case .missingStoragePath:
            return String(localized: "책 파일 정보가 없어요.")
        case .invalidStoragePath:
            return String(localized: "책 파일 경로를 확인해 주세요.")
        case .invalidFile:
            return String(localized: "EPUB 파일을 확인해 주세요.")
        case .fileTooLarge:
            return String(localized: "책 파일이 너무 커서 열 수 없어요.")
        case .unavailable:
            return String(localized: "책 파일을 불러오지 못했어요.")
        }
    }
}
