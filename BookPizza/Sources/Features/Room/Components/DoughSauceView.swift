import SwiftUI

/// 내 진도 21~40%: 숟가락의 이동 경로를 마스크로 써서 원본 소스가 지나간 자리에만 나타난다.
struct DoughSauceView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var startedAt = Date()
    @State private var heldTime = 0.0

    private var runs: Bool { !reduceMotion && scenePhase == .active }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: !runs)) { context in
            let time = heldTime + (runs ? max(0, context.date.timeIntervalSince(startedAt)) : 0)
            SauceSpreadingScene(time: time, reduceMotion: reduceMotion)
        }
        .onChange(of: runs) { _, running in
            if running { startedAt = Date() }
            else { heldTime += max(0, Date().timeIntervalSince(startedAt)) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("숟가락으로 도우에 소스를 바르는 중")
    }
}

private struct SauceSpreadingScene: View {
    let time: TimeInterval
    let reduceMotion: Bool
    private let contentScale: CGFloat = 1.1

    var body: some View {
        GeometryReader { geometry in
            let pose = SauceSpreadingPose(time: time, reduceMotion: reduceMotion)
            // 외부 배치 크기는 유지하고, 가운데를 기준으로 그림만 확대한다.
            let scale = min(geometry.size.width / 300, geometry.size.height / 170) * contentScale
            ZStack(alignment: .topLeading) {
                Image("pizza-sauce-dough")
                    .resizable().scaledToFit()
                    .frame(width: 217, height: 122)
                    .position(x: 118.5, y: 96)

                Image("pizza-tomato-sauce")
                    .resizable().scaledToFit()
                    .frame(width: 175, height: 82)
                    .mask {
                        if pose.progress > 0 {
                            SauceSpreadRoute.mask(progress: pose.progress)
                                .stroke(.white, style: StrokeStyle(lineWidth: SauceSpreadRoute.brushWidth,
                                                                    lineCap: .round, lineJoin: .round))
                        }
                    }
                    .position(x: 118.5, y: 86)

                // 숟가락 SVG의 볼 중심(20,32)을 소스 경로에 맞춘다.
                Image("pizza-sauce-spoon")
                    .resizable().scaledToFit()
                    .frame(width: 108, height: 49)
                    .position(x: pose.spoon.x + 54 - 20,
                              y: pose.spoon.y + 24.5 - 32)
                    .opacity(pose.spoonOpacity)

                ZStack {
                    Image("pizza-sauce-eye-whites")
                        .resizable().scaledToFit()
                    Image("pizza-sauce-eye-pupils")
                        .resizable().scaledToFit()
                        .offset(x: pose.pupilOffset)
                        .mask {
                            Image("pizza-sauce-eye-whites")
                                .resizable().scaledToFit()
                        }
                }
                .frame(width: 42, height: 42 * 30 / 51)
                .scaleEffect(1.1)
                .position(x: 118.5, y: 36)
            }
            .frame(width: 300, height: 170, alignment: .topLeading)
            .scaleEffect(scale, anchor: .topLeading)
            .position(x: geometry.size.width / 2 + 150 * (1 - scale),
                      y: geometry.size.height / 2 + 85 * (1 - scale))
        }
    }
}

private struct SauceSpreadingPose {
    // 바르기 → 완성 유지 → 같은 동작 역재생 → 빈 도우 유지.
    static let strokeDuration = 3.6
    static let holdDuration = 0.5
    static let cycleDuration = 2 * (strokeDuration + holdDuration)
    private static let centerPupilOffset: CGFloat = 5.5
    private static let rightPupilOffset: CGFloat = 9.5
    let progress: Double
    let spoonOpacity: Double
    let spoon: CGPoint
    let pupilOffset: CGFloat

    init(time: TimeInterval, reduceMotion: Bool) {
        let elapsed = time.isFinite ? max(0, time) : 0
        let t = elapsed.truncatingRemainder(dividingBy: Self.cycleDuration)
        let progress: Double
        if reduceMotion {
            progress = 1
        } else if t < Self.strokeDuration {
            progress = Self.ease(t / Self.strokeDuration)
        } else if t < Self.strokeDuration + Self.holdDuration {
            progress = 1
        } else {
            progress = 1 - Self.ease((t - Self.strokeDuration - Self.holdDuration) / Self.strokeDuration)
        }
        self.progress = progress
        let onSauce = SauceSpreadRoute.point(progress: progress)
        spoon = CGPoint(x: onSauce.x + 31, y: onSauce.y + 45)
        spoonOpacity = reduceMotion ? 0 : 1
        // 원본의 왼쪽 끝 시선을 기본으로, 가끔 정면 또는 오른쪽 끝을 번갈아 본다.
        // 흰자는 고정하고, 시선 이동 후에는 항상 왼쪽 끝으로 돌아온다.
        let gazeTime = elapsed.truncatingRemainder(dividingBy: 11.5)
        let looksRight = floor(elapsed / 11.5).truncatingRemainder(dividingBy: 2) == 1
        let target = looksRight ? Self.rightPupilOffset : Self.centerPupilOffset
        let lookAway = Self.ease((gazeTime - 3) / 0.35)
        let lookBack = Self.ease((gazeTime - 4.1) / 0.45)
        pupilOffset = reduceMotion ? 0 : target * (lookAway - lookBack)
    }

    private static func ease(_ value: Double) -> Double {
        let t = min(max(value, 0), 1)
        return t * t * (3 - 2 * t)
    }
}

/// 소스 이미지 안의 좌표. 마스크와 숟가락이 같은 경로를 같은 거리만큼 진행한다.
private enum SauceSpreadRoute {
    static let brushWidth: CGFloat = 22

    // 원본 소스 윤곽의 중심선을 따라 추출한 경로.
    private static let knots: [CGPoint] = [
        CGPoint(x: 90, y: 5),
        CGPoint(x: 57.5, y: 7.5),
        CGPoint(x: 29, y: 19),
        CGPoint(x: 7, y: 39),
        CGPoint(x: 8, y: 48.5),
        CGPoint(x: 10.5, y: 51.5),
        CGPoint(x: 17.5, y: 53),
        CGPoint(x: 27.5, y: 51),
        CGPoint(x: 46.5, y: 36),
        CGPoint(x: 71, y: 23.5),
        CGPoint(x: 106.5, y: 13.5),
        CGPoint(x: 128.5, y: 12),
        CGPoint(x: 133, y: 14),
        CGPoint(x: 133.5, y: 17),
        CGPoint(x: 132, y: 23),
        CGPoint(x: 126, y: 28),
        CGPoint(x: 100.5, y: 35),
        CGPoint(x: 96, y: 38.5),
        CGPoint(x: 71.5, y: 47),
        CGPoint(x: 46, y: 62),
        CGPoint(x: 43.5, y: 70),
        CGPoint(x: 47, y: 74),
        CGPoint(x: 65.5, y: 74),
        CGPoint(x: 80.5, y: 71),
        CGPoint(x: 115, y: 57),
        CGPoint(x: 138, y: 40),
        CGPoint(x: 145.5, y: 37),
        CGPoint(x: 149, y: 32.5),
        CGPoint(x: 165, y: 29.5),
        CGPoint(x: 168.5, y: 37.5),
        CGPoint(x: 162.5, y: 52.5),
        CGPoint(x: 152, y: 58.5),
        CGPoint(x: 146.5, y: 64.5),
        CGPoint(x: 118.5, y: 73),
    ]

    private static let points: [CGPoint] = {
        var output = [knots[0]]
        for i in 0..<(knots.count - 1) {
            let a = knots[max(0, i - 1)], b = knots[i]
            let c = knots[i + 1], d = knots[min(knots.count - 1, i + 2)]
            for step in 1...16 {
                let t = Double(step) / 16
                func coordinate(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
                    0.5 * (2*b + (-a+c)*t + (2*a-5*b+4*c-d)*t*t + (-a+3*b-3*c+d)*t*t*t)
                }
                output.append(CGPoint(x: coordinate(a.x, b.x, c.x, d.x),
                                      y: coordinate(a.y, b.y, c.y, d.y)))
            }
        }
        return output
    }()

    private static let distances: [Double] = {
        var result = [0.0]
        for (a, b) in zip(points, points.dropFirst()) {
            result.append(result.last! + hypot(b.x - a.x, b.y - a.y))
        }
        return result
    }()

    private static func location(progress: Double) -> (index: Int, point: CGPoint) {
        let target = min(max(progress, 0), 1) * distances.last!
        let index = (1..<distances.count).first { distances[$0] >= target } ?? distances.count - 1
        let length = distances[index] - distances[index - 1]
        let t = length > 0 ? (target - distances[index - 1]) / length : 0
        let a = points[index - 1], b = points[index]
        return (index, CGPoint(x: a.x + (b.x - a.x)*t, y: a.y + (b.y - a.y)*t))
    }

    static func point(progress: Double) -> CGPoint { location(progress: progress).point }

    static func mask(progress: Double) -> Path {
        let location = location(progress: progress)
        var path = Path()
        path.move(to: points[0])
        for point in points[1..<location.index] { path.addLine(to: point) }
        path.addLine(to: location.point)
        return path
    }
}
