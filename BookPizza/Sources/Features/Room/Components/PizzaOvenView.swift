import SwiftUI

/// 내 진도 61~80%: 화덕 불의 3단계 반복과 말풍선 피자의 눈 깜빡임.
struct PizzaOvenView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var startedAt = Date()
    @State private var heldTime = 0.0
    private let contentScale: CGFloat = 1.1

    private var runs: Bool { !reduceMotion && scenePhase == .active }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !runs)) { context in
            let time = heldTime + (runs ? max(0, context.date.timeIntervalSince(startedAt)) : 0)
            let pose = PizzaOvenPose(time: time, reduceMotion: reduceMotion)
            GeometryReader { geometry in
                let scale = min(geometry.size.width / 320, geometry.size.height / 290) * contentScale
                ZStack(alignment: .topLeading) {
                    Image("pizza-oven-hotpot")
                        .resizable().scaledToFit()
                        .frame(width: 287, height: 259)
                        .position(x: 148.5, y: 154.5)

                    Image(pose.fireAsset)
                        .resizable().scaledToFit()
                        .frame(width: pose.fireSize.width, height: pose.fireSize.height)
                        // 세 불꽃의 크기가 달라도 바닥은 같은 위치에 고정한다.
                        .position(x: 148.5, y: 247 - pose.fireSize.height / 2)

                    ZStack {
                        Image("pizza-oven-pizza-hot")
                            .resizable().scaledToFit()
                        Image("pizza-oven-pupils")
                            .resizable().scaledToFit()
                            // 검은자만 눈꺼풀 쪽으로 접혀 들어간다. 흰자와 눈꺼풀은 고정.
                            .scaleEffect(x: 1, y: 1 - pose.blink,
                                         anchor: UnitPoint(x: 0.5, y: 47 / 111))
                    }
                    .frame(width: 111, height: 111)
                    .position(x: 258, y: 55.5)
                }
                .frame(width: 320, height: 290, alignment: .topLeading)
                .scaleEffect(scale, anchor: .topLeading)
                .position(x: geometry.size.width / 2 + 160 * (1 - scale),
                          y: geometry.size.height / 2 + 145 * (1 - scale))
            }
        }
        .onChange(of: runs) { _, running in
            if running { startedAt = Date() }
            else { heldTime += max(0, Date().timeIntervalSince(startedAt)) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("화덕에서 피자를 굽는 중")
    }
}

private struct PizzaOvenPose {
    let fireAsset: String
    let fireSize: CGSize
    let blink: Double

    init(time: TimeInterval, reduceMotion: Bool) {
        let elapsed = time.isFinite ? max(0, time) : 0
        // 1 → 2 → 3 → 2: 가운데 불꽃을 거쳐 처음으로 자연스럽게 이어진다.
        let phase = reduceMotion ? 0 : elapsed.truncatingRemainder(dividingBy: 0.96)
        let frame = [0, 1, 2, 1][min(Int(phase / 0.24), 3)]
        fireAsset = ["pizza-oven-fire", "pizza-oven-fire2", "pizza-oven-fire3"][frame]
        fireSize = [CGSize(width: 55, height: 68), CGSize(width: 56, height: 71),
                    CGSize(width: 55, height: 73)][frame]

        // 약 5초마다 한 번: 닫기 0.12초 → 감은 상태 0.10초 → 뜨기 0.18초.
        let t = elapsed.truncatingRemainder(dividingBy: 5.3)
        blink = reduceMotion ? 0 : Self.ease((t - 3) / 0.12) - Self.ease((t - 3.22) / 0.18)
    }

    private static func ease(_ value: Double) -> Double {
        let t = min(max(value, 0), 1)
        return t * t * (3 - 2 * t)
    }
}
