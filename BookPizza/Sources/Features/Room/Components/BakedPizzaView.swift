import SwiftUI

/// 화덕 다음 제작 단계: 따뜻한 피자 위의 김과 가끔 눈을 깜빡이는 표정.
struct BakedPizzaView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var startedAt = Date()
    @State private var heldTime = 0.0
    private let contentScale: CGFloat = 1.1

    private var runs: Bool { !reduceMotion && scenePhase == .active }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: !runs)) { context in
            let time = heldTime + (runs ? max(0, context.date.timeIntervalSince(startedAt)) : 0)
            let pose = BakedPizzaPose(time: time, reduceMotion: reduceMotion)
            GeometryReader { geometry in
                let scale = min(geometry.size.width / 280, geometry.size.height / 280) * contentScale
                ZStack(alignment: .topLeading) {
                    ZStack {
                        Image("pizza-baked-pizza-baked")
                            .resizable().scaledToFit()
                        Image("pizza-baked-pupils")
                            .resizable().scaledToFit()
                            .scaleEffect(x: 1, y: 1 - pose.blink,
                                         anchor: UnitPoint(x: 0.5, y: 93 / 140))
                    }
                    .frame(width: 251, height: 140)
                    .position(x: 140, y: 200)

                    PizzaSteamView(time: time, reduceMotion: reduceMotion)
                        .frame(width: 280, height: 280)
                }
                .frame(width: 280, height: 280, alignment: .topLeading)
                .scaleEffect(scale, anchor: .topLeading)
                .position(x: geometry.size.width / 2 + 140 * (1 - scale),
                          y: geometry.size.height / 2 + 140 * (1 - scale))
            }
        }
        .onChange(of: runs) { _, running in
            if running { startedAt = Date() }
            else { heldTime += max(0, Date().timeIntervalSince(startedAt)) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("갓 구운 피자에서 김이 나는 중")
    }
}

private struct BakedPizzaPose {
    let blink: Double

    init(time: TimeInterval, reduceMotion: Bool) {
        let elapsed = time.isFinite ? max(0, time) : 0
        let t = elapsed.truncatingRemainder(dividingBy: 5.3)
        blink = reduceMotion ? 0 : Self.ease((t - 3) / 0.12) - Self.ease((t - 3.22) / 0.18)
    }

    private static func ease(_ value: Double) -> Double {
        let t = min(max(value, 0), 1)
        return t * t * (3 - 2 * t)
    }
}
