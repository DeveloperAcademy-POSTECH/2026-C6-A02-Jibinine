//
//  RoomCardCharacter.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/12/26.
//

/// 참여자가 해당 방에서 선택한 캐릭터의 표시 값. 저장 모델과 분리한다.
nonisolated enum RoomCardCharacter: String, CaseIterable {
    case basil
    case mushroom
    case tomato
    case olive
    case shrimp
    case pineapple

    var assetName: String { rawValue }

    var pizzaAssetName: String { "whole-pizza-\(rawValue)" }

    var title: String {
        switch self {
        case .basil: "바질"
        case .mushroom: "버섯"
        case .tomato: "토마토"
        case .olive: "올리브"
        case .shrimp: "새우"
        case .pineapple: "파인애플"
        }
    }
}
