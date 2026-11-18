//
//  PolicyDocument.swift
//  BookPizza
//
//  Created by kosoobin on 10/23/26.
//

import Foundation

/// 이용약관 / 개인정보 처리방침 / 회원 탈퇴 정책에서 함께 쓰는 운영 정보
nonisolated enum PolicyInfo {
    static let appName = "RETO"
    static let operatorName = String(localized: "팀 지빈이네")
    static let contactEmail = "buddyreading.jibin@gmail.com"
    /// 시행일 (세 문서가 같은 날짜를 사용). 문서 내용이 바뀌면 함께 갱신할 것
    static let effectiveDate = "2026.10.30"
}

/// 화면에 보여줄 정책 문서 (제목 + 머리말 + 항목들)
/// - 문서 내용: PolicyDocument+Terms / +Privacy / +AccountDeletion
/// - 화면: PolicyDocumentBox (회색 스크롤 박스), PolicyDocumentView (전체 화면)
nonisolated struct PolicyDocument: Sendable {
    nonisolated struct Section: Identifiable, Sendable {
        let title: LocalizedStringResource
        let body: LocalizedStringResource

        var id: String { String(localized: title) }
    }

    let title: LocalizedStringResource
    let introduction: LocalizedStringResource
    let sections: [Section]
}
