//
//  RoomCardCharacter.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/12/26.
//

import Foundation

/// 참여자가 해당 방에서 선택한 캐릭터의 표시 값. 저장 모델과 분리
nonisolated enum RoomCardCharacter: String, CaseIterable {
    case basil
    case mushroom
    case tomato
    case olive
    case shrimp
    case pineapple

    ///  토핑 선택 화면의 표시 순서
    static let toppingSelectionOrder: [Self] = [
        .tomato,
        .pineapple,
        .mushroom,
        .basil,
        .shrimp,
        .olive
    ]

    var assetName: String { rawValue }

    var pizzaAssetName: String { "whole-pizza-\(rawValue)" }

    /// 화면과 접근성 설명에 표시하는 캐릭터 이름
    var nickname: String {
        switch self {
        case .tomato: String(localized: "토미")
        case .pineapple: String(localized: "파인")
        case .mushroom: String(localized: "머쉬")
        case .basil: String(localized: "바즈")
        case .shrimp: String(localized: "깡")
        case .olive: String(localized: "올리")
        }
    }

    /// Firestore 저장값과 UI 캐릭터를 하나의 변환 규칙으로 연결
    var participantColor: ParticipantColor {
        switch self {
        case .tomato: .color1
        case .pineapple: .color2
        case .mushroom: .color3
        case .basil: .color4
        case .shrimp: .color5
        case .olive: .color6
        }
    }

    /// 저장된 색상을 UI 캐릭터로 변환
    init?(participantColor: ParticipantColor) {
        switch participantColor {
        case .color1: self = .tomato
        case .color2: self = .pineapple
        case .color3: self = .mushroom
        case .color4: self = .basil
        case .color5: self = .shrimp
        case .color6: self = .olive
        case .color7: return nil
        }
    }
}
