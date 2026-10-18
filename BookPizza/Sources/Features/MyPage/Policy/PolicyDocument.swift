//
//  PolicyDocument.swift
//  BookPizza
//
//  Created by kosoobin on 10/23/26.
//

import Foundation

/// 이용약관 / 개인정보 처리방침 / 회원 탈퇴 정책에서 함께 쓰는 운영 정보
nonisolated enum PolicyInfo {
    static let appName = "책을피자"
    static let operatorName = "팀 지빈이네"
    static let contactEmail = "buddyreading.jibin@gmail.com"
    /// TODO: 출시일이 정해지면 시행일로 교체 (세 문서가 같은 날짜를 사용)
    static let effectiveDate = "2026.10.23"
}

/// 화면에 보여줄 정책 문서 (제목 + 머리말 + 항목들)
/// - 문서 내용: PolicyDocument+Terms / +Privacy / +AccountDeletion
/// - 화면: PolicyDocumentBox (회색 스크롤 박스), PolicyDocumentView (전체 화면)
nonisolated struct PolicyDocument: Sendable {
    nonisolated struct Section: Identifiable, Sendable {
        let title: String
        let body: String

        var id: String { title }
    }

    let title: String
    let introduction: String
    let sections: [Section]
}
