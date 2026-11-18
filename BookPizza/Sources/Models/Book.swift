//
//  Book.swift
//  BookPizza
//
//  Created by kosoobin on 10/2/26.
//

import Foundation

/// 앱에 등록된 책 (책장, 책 검색, 방 생성에서 공용으로 사용)
nonisolated struct Book: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    let author: String
    /// 출판사 정보
    let publisher: String?

    /// 출간 연도 정보
    let publishedYear: Int?
    
    /// 종이책 쪽수. EPUB 논리 페이지 수와 별개의 서지정보
    let pageCount: Int?
    // 출판사, 출간 연도, 종이책 쪽수 정보가 없는 경우가 있어 옵셔널로 변경함 ~
    
    /// 장르 목록이 확정되면 enum으로 교체
    let genre: String

    /// 책 본문 언어
    /// 기존 Firestore 문서에 필드가 없는 경우를 호환하기 위해 선택값으로 유지한다. (없으면 국문)
    let language: BookLanguage?

    /// 책 소개
    let summary: String

    /// 책장·검색 목록 노출 여부
    /// 기존 Firestore 문서에 필드가 없는 경우를 호환하기 위해 선택값으로 유지한다.
    let isVisible: Bool?
    
    /// 표지 이미지 URL (Firebase Storage)
    let coverImageURL: String?
    
    /// Firebase Storage에 저장된 EPUB 파일 경로
    /// 기존 Firestore 문서와 호환되도록 EPUB 전환 중에는 선택 값으로 유지
    let epubStoragePath: String?

    /// 공통 EPUB 레이아웃 기준으로 계산된 논리 페이지 수
    var epubPageCount: Int?

    /// EPUB 원문을 가져온 출처 이름 (예: 위키문헌)
    let sourceName: String?

    /// EPUB 원문 출처 URL
    let sourceURL: String?

    /// 리뷰 별점 합계·리뷰 수. 리뷰가 바뀌면 Cloud Function(updateBookRating)이 갱신
    /// - 앱은 읽기만 하고, 값이 없는 예전 문서는 nil → 리뷰를 불러와 계산
    var ratingSum: Double? = nil
    var reviewCount: Int? = nil
}

nonisolated extension Book {
    /// 책 문서에 저장된 별점 집계 기준 평균 (리뷰가 없거나 집계 전이면 nil)
    var storedAverageRating: Double? {
        guard let ratingSum, let reviewCount, reviewCount > 0 else { return nil }
        return ratingSum / Double(reviewCount)
    }
}

nonisolated extension Book {
    /// EPUBDocumentLoader가 허용하는 논리 페이지 수와 동일한 상한이다.
    static let maximumEPUBPageCount = 5_000

    enum EPUBPaginationError: LocalizedError, Equatable {
        case invalidPageCount
        case sourceChanged

        var errorDescription: String? {
            switch self {
            case .invalidPageCount: String(localized: "EPUB 전체 페이지 수를 확인해 주세요.")
            case .sourceChanged: String(localized: "책 파일 정보가 변경되었어요. 책을 다시 열어 주세요.")
            }
        }
    }

    /// `isVisible` 필드가 없던 기존 책은 기존 동작처럼 목록에 노출한다.
    var isVisibleInCatalog: Bool {
        isVisible ?? true
    }

    /// `language` 필드가 없던 기존 책은 국문으로 처리한다.
    var resolvedLanguage: BookLanguage {
        language ?? .korean
    }

    /// 측정한 EPUB 경로가 현재 책의 경로와 같은지 확인한 뒤 전체 쪽수를 반영한다.
    mutating func recordEPUBPageCount(_ pageCount: Int, storagePath: String) throws {
        guard (1...Self.maximumEPUBPageCount).contains(pageCount) else {
            throw EPUBPaginationError.invalidPageCount
        }
        guard storagePath == "books/\(id)/content.epub", epubStoragePath == storagePath else {
            throw EPUBPaginationError.sourceChanged
        }
        epubPageCount = pageCount
    }

    /// 책 카드와 상세 화면에서 공통으로 사용하는 서지정보 문자열
    var bibliographicSubtitle: String {
        var components = [author]

        if let publisher = publisher?.trimmingCharacters(in: .whitespacesAndNewlines),
           !publisher.isEmpty {
            components.append(publisher)
        }

        if let publishedYear, publishedYear > 0 {
            components.append(String(publishedYear))
        }

        return components.joined(separator: " · ")
    }

    /// VoiceOver로 읽을 서지정보 문장. 화면용(bibliographicSubtitle)의 "·"와 숫자만 있는 연도를 말로 풀어 쓴다
    /// - 예) "한강 지음. 문학동네, 2014년 출판" / 출판사가 없으면 "한강 지음. 2014년 출판" / 둘 다 없으면 "한강 지음"
    var bibliographicAccessibilityText: String {
        var sentences = [String(localized: "\(author) 지음")]

        var publication: [String] = []
        if let publisher = publisher?.trimmingCharacters(in: .whitespacesAndNewlines), !publisher.isEmpty {
            publication.append(publisher)
        }
        if let publishedYear, publishedYear > 0 {
            publication.append(String(localized: "\(publishedYear)년"))
        }
        if !publication.isEmpty {
            sentences.append(String(localized: "\(publication.joined(separator: ", ")) 출판"))
        }

        return sentences.joined(separator: ". ")
    }

    /// EPUB의 전체 쪽수를 모르면 0을 반환해 진도를 미확인으로 표시한다.
    /// 종이책 쪽수로 나누면 EPUB의 진도·완독 기준이 달라지므로, 기존 비 EPUB 데이터에만 대체값을 쓴다.
    var progressPageCount: Int {
        if let epubPageCount, (1...Self.maximumEPUBPageCount).contains(epubPageCount) {
            return epubPageCount
        }

        if let epubStoragePath, !epubStoragePath.isEmpty { return 0 }

        if let pageCount, pageCount > 0 {
            return pageCount
        }

        return 0
    }
}
