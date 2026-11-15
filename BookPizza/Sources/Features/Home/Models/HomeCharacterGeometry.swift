import CoreGraphics
import Foundation

/// 캐릭터 표시와 물리 계산이 같은 크기·고정 배치를 사용하도록 한다.
nonisolated enum HomeCharacterGeometry {
    static func diameter(in size: CGSize, isPhone: Bool = false) -> CGFloat {
        let widthBased = isPhone ? min(size.width * 0.28, 175)
            : (size.width >= 650 ? min(size.width * 0.185, 230) : min(size.width * 0.24, 155))
        return min(size.height * 0.42, widthBased)
    }

    static func physicsRadius(in size: CGSize, isPhone: Bool = false) -> CGFloat {
        min(diameter(in: size, isPhone: isPhone) * 0.4, min(size.width / 12 * 0.96, size.height * 0.38))
    }

    static func position(for index: Int, in size: CGSize, selectedIndex: Int?, compact: Bool, isPhone: Bool = false) -> CGPoint {
        let heightRatio: CGFloat
        if let selectedIndex {
            heightRatio = !isPhone && compact && size.width >= 500 ? 0.88
                : (compact ? (index == selectedIndex ? 0.74 : 0.88) : (index == selectedIndex ? 0.65 : 0.83))
        } else {
            heightRatio = 0.53
        }
        let inset = diameter(in: size, isPhone: isPhone) * 0.56 + 6
        let usesRestingHeight = isPhone && (selectedIndex == nil || selectedIndex != index)
        return CGPoint(x: inset + max(0, size.width - inset * 2) * CGFloat(index) / 5,
                       y: usesRestingHeight ? size.height - physicsRadius(in: size, isPhone: isPhone)
                           : min(size.height - diameter(in: size, isPhone: isPhone) * 0.6, size.height * heightRatio))
    }

    static func speechWidth(in size: CGSize, selectedIndex: Int, compact: Bool, isPhone: Bool = false) -> CGFloat {
        let character = position(for: selectedIndex, in: size, selectedIndex: selectedIndex, compact: compact, isPhone: isPhone)
        let room = max(character.x, size.width - character.x) - diameter(in: size, isPhone: isPhone) * 0.68 - 20
        return min(compact ? min(168, size.width * 0.43) : 230, max(80, room))
    }

    /// 실제 글 높이로 측정하고, 선택한 캐릭터 옆에 간격을 두고 놓는다.
    static func speechFrame(in size: CGSize, selectedIndex: Int, compact: Bool, bubbleSize: CGSize, isPhone: Bool = false,
                            recommendationHeight: CGFloat? = nil) -> CGRect {
        let character = position(for: selectedIndex, in: size, selectedIndex: selectedIndex, compact: compact, isPhone: isPhone)
        let right = character.x > size.width / 2
        let gap = diameter(in: size, isPhone: isPhone) * 0.68 + 8
        let x = right ? character.x - gap - bubbleSize.width : character.x + gap
        let top = compact ? (recommendationHeight ?? HomeRecommendationLayout.recommendationHeight(availableWidth: size.width - 40, isPhone: isPhone)) + 16 : 8
        let preferredY = character.y - diameter(in: size, isPhone: isPhone) * 0.12 - bubbleSize.height / 2
        let y = max(top, min(preferredY, size.height - bubbleSize.height - 8))
        return CGRect(origin: CGPoint(x: x, y: y), size: bubbleSize)
    }

    static func angle(for index: Int, nearest current: Double? = nil) -> Double {
        let fixed: Double = [-20, 25, -15, -65, -30, 20][index]
        guard let current else { return fixed }
        // 여러 바퀴 굴렀어도 고정 자세까지는 가장 짧은 방향으로 회전한다.
        return fixed + ((current - fixed) / 360).rounded() * 360
    }
}
