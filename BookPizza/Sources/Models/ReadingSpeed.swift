//
//  ReadingSpeed.swift
//  BookPizza
//
//  Created by kosoobin on 10/2/26.
//

import Foundation

nonisolated enum ReadingSpeed: String, Codable, CaseIterable {
    case slow
    case normal
    case fast

    /// 선택 카드 제목
    var title: String {
        switch self {
        case .slow: "천천히"
        case .normal: "보통"
        case .fast: "빠르게"
        }
    }

    /// 선택 카드 설명 (`description`은 Swift 기본 프로퍼티와 겹쳐서 summary로 명명)
    var summary: String {
        switch self {
        case .slow: "여유롭게 음미하며 읽어요."
        case .normal: "꾸준한 속도로 읽어요."
        case .fast: "짧은 시간에 집중해서 읽어요."
        }
    }
}
