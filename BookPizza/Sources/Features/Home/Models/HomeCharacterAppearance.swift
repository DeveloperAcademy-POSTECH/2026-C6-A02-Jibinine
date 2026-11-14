import SwiftUI

extension RoomCardCharacter {
    var homeReadableAccentColor: Color {
        HomeAccessibleColor.readable(homeAccentColor, on: homeBackgroundColor)
    }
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

/// 디자인 토큰의 색조를 유지하면서 작은 글씨의 명암 대비를 확보한다.
@MainActor enum HomeAccessibleColor {
    static func readable(_ foreground: Color, on background: Color) -> Color {
        func components(_ color: Color) -> [CGFloat] {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
                .getRed(&r, green: &g, blue: &b, alpha: &a)
            return [r, g, b]
        }
        func luminance(_ rgb: [CGFloat]) -> CGFloat {
            zip(rgb, [CGFloat(0.2126), 0.7152, 0.0722]).reduce(0) { total, pair in
                let value = pair.0 <= 0.04045 ? pair.0 / 12.92 : pow((pair.0 + 0.055) / 1.055, 2.4)
                return total + value * pair.1
            }
        }
        let original = components(foreground)
        let backdrop = luminance(components(background))
        func ratio(_ rgb: [CGFloat]) -> CGFloat {
            let value = luminance(rgb)
            return (max(value, backdrop) + 0.05) / (min(value, backdrop) + 0.05)
        }
        if ratio(original) >= 5 { return foreground }
        // 밝은 말풍선의 흰 글자도 같은 토큰에서 어두운 방향으로 보정한다.
        for step in 1...100 {
            let rgb = original.map { $0 * (1 - CGFloat(step) / 100) }
            if ratio(rgb) >= 5 {
                return Color(red: Double(rgb[0]), green: Double(rgb[1]), blue: Double(rgb[2]))
            }
        }
        return .textPrimary
    }
}

/// 홈 전용 에셋. 방 상세의 기존 피자 상자 바닥과 구분한다.
enum HomeAssets {
    /// 함께 구운 피자가 없을 때만 쓰는 박스 안쪽 바닥.
    static let emptyPizzaBoxBottom = "home-empty-pizza-box-bottom"
}
