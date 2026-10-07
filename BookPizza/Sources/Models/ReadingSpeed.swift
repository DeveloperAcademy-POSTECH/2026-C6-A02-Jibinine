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

    // TODO: 프로필 설정 화면 선택지 아래 설명 문구
    // slow   → "천천히 읽는 걸 선호해요."
    // normal → "평범한 속도로 읽어요."
    // fast   → "빠르게 읽는 편이에요."
    // var description: String { ... }
}
