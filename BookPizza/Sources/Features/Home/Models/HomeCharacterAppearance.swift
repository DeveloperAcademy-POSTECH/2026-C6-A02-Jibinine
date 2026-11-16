import SwiftUI

extension RoomCardCharacter {
    var homeBackgroundColor: Color {
        switch self {
        case .tomato: .surfaceCharacterTomato
        case .basil: .surfaceCharacterBasil
        case .mushroom: .surfaceCharacterMushroom
        case .olive: .surfaceCharacterOlive
        case .shrimp: .surfaceCharacterShrimp
        case .pineapple: .surfaceCharacterPineapple
        }
    }

    /// 말풍선은 밝은 제목색과 분리해 흰 글자가 읽히는 진한 캐릭터색을 사용한다.
    var homeSpeechBackgroundColor: Color {
        Color("color-semantic/surface-home-speech-" + rawValue)
    }

    /// 타이틀·추천 문구·말풍선에 공통으로 사용하는 캐릭터 강조색.
    var homeAccentColor: Color {
        switch self {
        case .tomato: .textCharacterTomato
        case .basil: .textCharacterBasil
        case .mushroom: .textCharacterMushroom
        case .olive: .textCharacterOlive
        case .shrimp: .textCharacterShrimp
        case .pineapple: .textCharacterPineapple
        }
    }
}

/// 홈 전용 에셋. 방 상세의 기존 피자 상자 바닥과 구분한다.
enum HomeAssets {
    /// 함께 구운 피자가 없을 때만 쓰는 박스 안쪽 바닥.
    static let emptyPizzaBoxBottom = "home-empty-pizza-box-bottom"
}
