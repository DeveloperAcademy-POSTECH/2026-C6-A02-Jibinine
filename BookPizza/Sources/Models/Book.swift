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

    // 평균 별점, 평가 수는 저장하지 않음 → Review에서 bookId로 조회해 계산
}
