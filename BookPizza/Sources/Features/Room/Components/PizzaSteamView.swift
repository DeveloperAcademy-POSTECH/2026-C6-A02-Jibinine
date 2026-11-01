import SwiftUI

/// 단일 SVG의 세 덩어리를 나눠, 크기 변화와 상승·소멸을 시간차로 반복한다.
struct PizzaSteamView: View {
    static let cycleDuration: TimeInterval = 3.6
    let time: TimeInterval
    let reduceMotion: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<3) { index in
                let crop = Self.crops[index]
                let pose = PizzaSteamPose(time: time, index: index, reduceMotion: reduceMotion)
                Image("pizza-steam")
                    .resizable()
                    .frame(width: 125, height: 114)
                    .offset(x: 62.5 - crop.midX, y: 57 - crop.midY)
                    .frame(width: crop.width, height: crop.height)
                    .clipped()
                    .scaleEffect(pose.scale)
                    // 원본 SVG의 50% 불투명도를 보존해 과하게 진해지지 않게 한다.
                    .opacity(pose.opacity)
                    .position(x: Self.origins[index].x + pose.drift,
                              y: Self.origins[index].y - pose.rise)
            }
        }
        .frame(width: 280, height: 280, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // 원본 안의 큰 덩어리, 중간 덩어리, 작은 덩어리. 외곽에 0.4pt 여유.
    private static let crops = [
        CGRect(x: -0.4, y: 9.26, width: 69.35, height: 82.44),
        CGRect(x: 71.65, y: 54.97, width: 53.74, height: 58.64),
        CGRect(x: 72.87, y: -0.4, width: 39.26, height: 35.34),
    ]
    private static let origins = [CGPoint(x: 122, y: 112), CGPoint(x: 166, y: 130),
                                  CGPoint(x: 148, y: 110)]
}

private struct PizzaSteamPose {
    static let duration = PizzaSteamView.cycleDuration
    let scale: Double
    let opacity: Double
    let rise: Double
    let drift: Double

    init(time: TimeInterval, index: Int, reduceMotion: Bool) {
        guard !reduceMotion else {
            scale = 0.7; opacity = 0.55; rise = 12; drift = 0
            return
        }
        let elapsed = time.isFinite ? max(0, time) : 0
        let delay = Double(index) * 0.85
        let t = (elapsed + Self.duration - delay).truncatingRemainder(dividingBy: Self.duration)
        let progress = t / Self.duration
        let eased = Self.ease(progress)
        switch index {
        case 0: scale = 1 - 0.72 * eased // 큰 연기: 올라가며 작아짐.
        case 2: scale = 0.5 + 0.75 * eased // 작은 연기: 올라가며 커짐.
        default: scale = 0.8 - 0.35 * eased
        }
        rise = 72 * progress
        // 모양은 고정하고, 아주 살짝 옆으로만 흘러간다.
        drift = sin(progress * .pi) * (index == 1 ? 5 : -4)
        opacity = 0.65 * Self.ease(t / 0.3) * (1 - Self.ease((t - 2.65) / 0.65))
    }

    private static func ease(_ value: Double) -> Double {
        let t = min(max(value, 0), 1)
        return t * t * (3 - 2 * t)
    }
}
