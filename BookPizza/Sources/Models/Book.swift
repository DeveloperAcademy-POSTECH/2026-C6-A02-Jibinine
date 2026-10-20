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
    let publisher: String
    let publishedYear: Int
    
    /// 진도율 계산의 분모
    let pageCount: Int
    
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
