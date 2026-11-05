import SwiftUI

/// 각 숫자는 해당 두 프레임 사이를 변형하는 데 걸리는 시간(초).
/// 숫자가 클수록 그 구간이 느려진다. 합계가 한 바퀴 시간이다.
private enum DoughSpinSettings {
    // 중간 자세마다 멈추지 않게 앞뒤 구간의 속도를 연결한다. 0이면 각 자세에서 감속한다.
    static let tangentStrength = 0.8

    static let segmentDurations: [TimeInterval] = [
        0.25, // 1 → 2
        0.25, // 2 → 3
        0.25, // 3 → 4
        0.25, // 4 → 5
        0.25, // 5 → 6
        0.25, // 6 → 7
        0.15, // 7 → 8
        0.25, // 8 → 1
    ]
}

/// 재생과 프리뷰가 함께 사용하는 구간별 시간 계산.
private struct DoughSpinTiming {
    let durations: [TimeInterval]

    init(durations: [TimeInterval]) {
        // 편집 중 누락된 값과 0·음수·NaN으로 인한 나눗셈 오류를 방지한다.
        self.durations = (0..<8).map { index in
            guard durations.indices.contains(index), durations[index].isFinite else { return 0.45 }
            return max(0.05, durations[index])
        }
    }

    var cycleDuration: TimeInterval { durations.reduce(0, +) }

    func phase(at elapsed: TimeInterval) -> Double {
        guard elapsed.isFinite else { return 0 }
        var remaining = elapsed.truncatingRemainder(dividingBy: cycleDuration)
        if remaining < 0 { remaining += cycleDuration }
        for (index, duration) in durations.enumerated() {
            if remaining < duration { return Double(index) + remaining / duration }
            remaining -= duration
        }
        return 0
    }

    func time(at phase: Double) -> TimeInterval {
        guard phase.isFinite else { return 0 }
        let wrapped = (phase.truncatingRemainder(dividingBy: 8) + 8)
            .truncatingRemainder(dividingBy: 8)
        let index = Int(wrapped)
        return durations.prefix(index).reduce(0, +) + (wrapped - Double(index)) * durations[index]
    }

    func advance(from phase: Double, by elapsed: TimeInterval) -> Double {
        self.phase(at: time(at: phase) + elapsed)
    }
}

/// SVG 원본에서 추출한 두 색 면의 윤곽을 보간하는 독립형 도우 실험 뷰.
/// 방 상세의 내 진도 0~20% 구간에서 표시한다.
struct DoughSpinView: View {
    var isPlaying = true
    var playbackRate = 1.0
    private let timing = DoughSpinTiming(durations: DoughSpinSettings.segmentDurations)
    var body: some View {
        let rate = playbackRate.isFinite && playbackRate > 0 ? playbackRate : 1
        return RoomIllustrationTimeline(cycleDuration: timing.cycleDuration / rate,
                                 minimumInterval: 1 / 60, isPlaying: isPlaying) { time, stopped in
            DoughSpinComposition(phase: stopped ? 0 : timing.phase(at: time * rate))
        }
        .accessibilityLabel("손 위에서 회전하는 피자 도우")
    }

}

/// 홈의 완독 피자 빈 상태. 첫 프레임의 도우만 고정하고 눈은 5초마다 깜빡인다.
struct RestingDoughView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var eyesClosed = false

    private var canBlink: Bool { scenePhase == .active && !reduceMotion }

    var body: some View {
        GeometryReader { geometry in
            // 첫 프레임의 도우 윤곽만 기준으로 삼아 손이 있던 여백도 제거한다.
            let artwork = CGRect(x: 42, y: 94, width: 167, height: 62)
            let scale = min(geometry.size.width / artwork.width, geometry.size.height / artwork.height)
            let side = 250 * scale
            ZStack(alignment: .topLeading) {
                DoughMorphFrame(phase: 0, interpolates: false)
                    .frame(width: side, height: side)

                ZStack {
                    Image("pizza-sauce-eye-whites")
                        .resizable().scaledToFit()
                    Image("pizza-sauce-eye-pupils")
                        .resizable().scaledToFit()
                        .offset(x: 44 * 5.5 / 51)
                        .mask {
                            Image("pizza-sauce-eye-whites")
                                .resizable().scaledToFit()
                        }
                }
                .frame(width: 44, height: 44 * 30 / 51)
                .scaleEffect(x: scale, y: scale * (eyesClosed ? 0.06 : 1))
                .position(x: 100 * scale, y: 111 * scale)
            }
            .frame(width: side, height: side)
            .position(x: geometry.size.width / 2 + (125 - artwork.midX) * scale,
                      y: geometry.size.height / 2 + (125 - artwork.midY) * scale)
        }
        .task(id: canBlink) {
            eyesClosed = false
            guard canBlink else { return }
            do {
                while !Task.isCancelled {
                    try await Task.sleep(for: .seconds(4.76))
                    withAnimation(.easeInOut(duration: 0.12)) { eyesClosed = true }
                    try await Task.sleep(for: .seconds(0.12))
                    withAnimation(.easeInOut(duration: 0.12)) { eyesClosed = false }
                    try await Task.sleep(for: .seconds(0.12))
                }
            } catch { eyesClosed = false }
        }
        .accessibilityHidden(true)
    }
}

/// 손을 고정된 뒷면 레이어에 두고 도우만 앞에서 변형한다.
private struct DoughSpinComposition: View {
    var phase: Double
    var interpolates = true

    // 원본 도우 캔버스 250 × 250 기준. 손을 조금 내려 도우와 간격을 둔다.
    private enum HandLayout {
        static let width = 96.0
        static let top = 142.0
        static let centerX = 125.0
        static let aspectRatio = 205.0 / 244.0
    }

    var body: some View {
        GeometryReader { geometry in
            let handHeight = HandLayout.width / HandLayout.aspectRatio
            // SVG 원본의 빈 캔버스가 아닌, 도우 전체 회전 범위와 손목 끝을 기준으로 맞춘다.
            let artwork = CGRect(x: 42, y: 82, width: 167,
                                 height: HandLayout.top + handHeight - 82)
            let scale = min(geometry.size.width / artwork.width,
                            geometry.size.height / artwork.height)
            let side = 250 * scale
            ZStack(alignment: .topLeading) {
                Image("dough-spinning-hand")
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(width: HandLayout.width * scale, height: handHeight * scale)
                    .position(x: HandLayout.centerX * scale,
                              y: (HandLayout.top + handHeight / 2) * scale)

                DoughMorphFrame(phase: phase, interpolates: interpolates)
                    .frame(width: side, height: side)

            }
            .frame(width: side, height: side)
            .position(x: (geometry.size.width - artwork.width * scale) / 2
                          + (125 - artwork.minX) * scale,
                      y: geometry.size.height - artwork.maxY * scale + 125 * scale)
        }
        .accessibilityHidden(true)
    }
}

/// 같은 phase를 전달해 원본 프레임 교체와 윤곽 보간을 비교할 수 있다.
private struct DoughMorphFrame: View {
    var phase: Double
    var interpolates = true
    private let frames = DoughMorphData.shared

    var body: some View {
        ZStack {
            if let frames {
                ForEach(frames.colors.indices, id: \.self) { layer in
                    DoughContour(points: frames.points(at: phase, layer: layer,
                                                       interpolates: interpolates),
                                 canvasSize: frames.canvasSize)
                        .fill(frames.color(at: layer))
                }
            } else {
                Text("도우 프레임 데이터를 불러오지 못했어요")
                    .font(.caption)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

private struct DoughContour: Shape {
    let points: [CGPoint]
    let canvasSize: Double

    func path(in rect: CGRect) -> Path {
        guard let first = points.first else { return Path() }
        // SVG의 정사각 캔버스와 원본 여백을 유지한다.
        let scale = min(rect.width, rect.height) / canvasSize
        let origin = CGPoint(x: rect.midX - canvasSize * scale / 2,
                             y: rect.midY - canvasSize * scale / 2)
        func position(_ p: CGPoint) -> CGPoint {
            CGPoint(x: origin.x + p.x * scale, y: origin.y + p.y * scale)
        }
        var path = Path()
        path.move(to: position(first))
        for point in points.dropFirst() { path.addLine(to: position(point)) }
        path.closeSubpath()
        return path
    }
}

private struct DoughMorphData: Decodable {
    let canvasSize: Double
    let colors: [String]
    let frames: [[[[Double]]]]
    // segment → layer → previous/start/end/after → point → x/y
    let segments: [[[[[Double]]]]]

    static let shared: Self? = {
        guard let url = Bundle.main.url(forResource: "dough-morph-frames", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(Self.self, from: data),
              decoded.canvasSize > 0, decoded.frames.count == 8,
              decoded.segments.count == 8, decoded.colors.count == 2,
              decoded.frames.allSatisfy({ $0.count == 2 && $0.allSatisfy {
                  $0.count == 160 && $0.allSatisfy { $0.count == 2 && $0.allSatisfy(\.isFinite) }
              }}),
              decoded.segments.allSatisfy({ $0.count == 2 && $0.allSatisfy {
                  $0.count == 4 && $0.allSatisfy {
                      $0.count == 160 && $0.allSatisfy { $0.count == 2 && $0.allSatisfy(\.isFinite) }
                  }
              }}) else { return nil }
        return decoded
    }()

    func color(at index: Int) -> Color {
        let hex = UInt32(colors[index].dropFirst(), radix: 16) ?? 0
        return Color(.sRGB, red: Double((hex >> 16) & 255) / 255,
                     green: Double((hex >> 8) & 255) / 255,
                     blue: Double(hex & 255) / 255, opacity: 1)
    }

    func points(at phase: Double, layer: Int, interpolates: Bool) -> [CGPoint] {
        let wrapped = phase.isFinite ? (phase.truncatingRemainder(dividingBy: 8) + 8)
            .truncatingRemainder(dividingBy: 8) : 0
        let index = Int(wrapped)
        guard interpolates else { return frames[index][layer].map { CGPoint(x: $0[0], y: $0[1]) } }
        let t = wrapped - Double(index)
        let neighbors = segments[index][layer]
        let timing = DoughSpinTiming(durations: DoughSpinSettings.segmentDurations)
        let previousDuration = timing.durations[(index + 7) % 8]
        let duration = timing.durations[index]
        let nextDuration = timing.durations[(index + 1) % 8]
        return neighbors[1].indices.map { point in
            func coordinate(_ axis: Int) -> Double {
                interpolate(neighbors[0][point][axis], neighbors[1][point][axis],
                            neighbors[2][point][axis], neighbors[3][point][axis], t: t,
                            previousDuration: previousDuration, duration: duration,
                            nextDuration: nextDuration)
            }
            return CGPoint(x: coordinate(0), y: coordinate(1))
        }
    }

    // 실제 구간 길이를 반영한 cubic Hermite 보간.
    // 같은 자세의 출발·도착 속도를 공유해 구간 경계와 8→1 반복의 속도 단절을 줄인다.
    private func interpolate(_ a: Double, _ b: Double, _ c: Double, _ d: Double,
                             t: Double, previousDuration: Double,
                             duration: Double, nextDuration: Double) -> Double {
        let strength = DoughSpinSettings.tangentStrength
        let m0 = (c - a) / (previousDuration + duration) * duration * strength
        let m1 = (d - b) / (duration + nextDuration) * duration * strength
        let t2 = t * t, t3 = t2 * t
        return (2*t3 - 3*t2 + 1)*b + (t3 - 2*t2 + t)*m0
            + (-2*t3 + 3*t2)*c + (t3 - t2)*m1
    }
}

