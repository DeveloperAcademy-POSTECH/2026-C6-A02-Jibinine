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
    /// 출판사 정보가 원문에 없을 수 있다.
    let publisher: String?

    /// 출간 연도 정보가 원문에 없을 수 있다.
    let publishedYear: Int?
    
    /// 종이책 쪽수. EPUB 논리 페이지 수와 별개의 서지정보다.
    let pageCount: Int?
    
    /// 장르 목록이 확정되면 enum으로 교체
    let genre: String
    
    /// 책 소개
    let summary: String
    
    /// 표지 이미지 URL (Firebase Storage)
    let coverImageURL: String?
    
    /// 읽기 화면에서 보여줄 PDF URL (Firebase Storage) - 책 데이터 수급 방식 확정 시 재검토
    let pdfURL: String?

    /// Firebase Storage에 저장된 EPUB 파일 경로
    /// 기존 Firestore 문서와 호환되도록 EPUB 전환 중에는 선택 값으로 유지한다.
    let epubStoragePath: String?

    /// 공통 EPUB 레이아웃 기준으로 계산된 논리 페이지 수
    let epubPageCount: Int?

    /// EPUB 원문을 가져온 출처 이름 (예: 위키문헌)
    let sourceName: String?

    /// EPUB 원문 출처 URL
    let sourceURL: String?

    // 평균 별점, 평가 수는 저장하지 않음 → Review에서 bookId로 조회해 계산
}

nonisolated extension Book {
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

    /// 독서 진도 계산은 EPUB 논리 페이지 수를 우선하고 기존 데이터로 대체한다.
    var progressPageCount: Int {
        if let epubPageCount, epubPageCount > 0 {
            return epubPageCount
        }

        if let pageCount, pageCount > 0 {
            return pageCount
        }

        return 0
    }
}
