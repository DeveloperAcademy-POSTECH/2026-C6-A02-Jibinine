import CoreGraphics
import Foundation

/// 캐릭터 표시와 물리 계산이 같은 크기·고정 배치를 사용하도록 한다.
nonisolated enum HomeCharacterGeometry {
    static func diameter(in size: CGSize) -> CGFloat {
        size.width >= 650 ? min(size.width * 0.21, 260) : min(size.width * 0.26, 170)
    }

    static func position(for index: Int, in size: CGSize, selectedIndex: Int?, compact: Bool) -> CGPoint {
        let heightRatio: CGFloat
        if let selectedIndex {
            heightRatio = compact ? (index == selectedIndex ? 0.74 : 0.88) : (index == selectedIndex ? 0.65 : 0.83)
        } else {
            heightRatio = 0.53
        }
        return CGPoint(x: size.width * (CGFloat(index) / 5 * 0.92 + 0.04), y: size.height * heightRatio)
    }

    static func angle(for index: Int, nearest current: Double? = nil) -> Double {
        let fixed: Double = [-20, 25, -15, -65, -30, 20][index]
        guard let current else { return fixed }
        // 여러 바퀴 굴렀어도 고정 자세까지는 가장 짧은 방향으로 회전한다.
        return fixed + ((current - fixed) / 360).rounded() * 360
    }
}
