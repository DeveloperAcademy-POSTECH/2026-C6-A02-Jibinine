import SwiftUI

/// 치즈 도우 위에 방 멤버의 토핑이 내려앉았다가 다시 떠오르는 반복 장면.
struct DoughToppingsView: View {
    let toppings: [RoomCardCharacter]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var startedAt = Date()
    @State private var heldTime = 0.0

    private var runs: Bool { !reduceMotion && scenePhase == .active }
    private var pieces: [PizzaToppingPiece] { PizzaToppingPiece.make(for: toppings) }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: !runs)) { context in
            let time = heldTime + (runs ? max(0, context.date.timeIntervalSince(startedAt)) : 0)
            GeometryReader { geometry in
                let scale = min(geometry.size.width / 280, geometry.size.height / 230) * 1.1
                ZStack(alignment: .topLeading) {
                    Image("pizza-topping-dough-cheese")
                        .resizable().scaledToFit()
                        .frame(width: 217, height: 122)
                        .position(x: 139.5, y: 161)
                    ForEach(Array(pieces.enumerated()), id: \.element.id) { index, piece in
                        let pose = ToppingLandingPose(time: time, index: index,
                                                      landingY: piece.landing.y, reduceMotion: reduceMotion)
                        topping(piece)
                            .scaleEffect(x: pose.scaleX, y: pose.scaleY)
                            .position(x: piece.landing.x, y: piece.landing.y + pose.offsetY)
                    }
                    // 흰자·검은자를 함께 고정한다. 시선 이동은 적용하지 않는다.
                    ZStack {
                        Image("pizza-sauce-eye-whites").resizable().scaledToFit()
                        Image("pizza-sauce-eye-pupils").resizable().scaledToFit()
                    }
                    .frame(width: 46.2, height: 46.2 * 30 / 51)
                    .position(x: 139.5, y: 194)
                }
                .frame(width: 280, height: 230, alignment: .topLeading)
                .scaleEffect(scale, anchor: .topLeading)
                .position(x: geometry.size.width / 2 + 140 * (1 - scale),
                          y: geometry.size.height / 2 + 115 * (1 - scale))
            }
        }
        .onChange(of: runs) { _, running in
            if running { startedAt = Date() }
            else { heldTime += max(0, Date().timeIntervalSince(startedAt)) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("치즈 도우 위에 토핑을 올리는 중")
    }

    private func topping(_ piece: PizzaToppingPiece) -> some View {
        // 원본 SVG의 배치를 보존하면서 개별 조각만 잘라 각각 움직인다.
        Image(piece.asset)
            .resizable()
            .frame(width: piece.sourceSize.width, height: piece.sourceSize.height)
            .offset(x: piece.sourceSize.width / 2 - piece.crop.midX,
                    y: piece.sourceSize.height / 2 - piece.crop.midY)
            .frame(width: piece.crop.width, height: piece.crop.height)
            .clipped()
    }
}

private struct PizzaToppingPiece: Identifiable {
    let id: String
    let asset: String
    let sourceSize: CGSize
    let crop: CGRect
    let landing: CGPoint

    static func make(for toppings: [RoomCardCharacter]) -> [Self] {
        let selected = Set(toppings)
        var pieces: [Self] = []
        // 각 재료 SVG 안의 조각 좌표. 도우의 왼쪽 위는 (31,100).
        func add(_ character: RoomCardCharacter, size: CGSize, origin: CGPoint, rects: [CGRect]) {
            guard selected.contains(character) else { return }
            for (index, crop) in rects.enumerated() {
                pieces.append(Self(id: "\(character.rawValue)-\(index)",
                                   asset: "pizza-topping-\(character.rawValue)",
                                   sourceSize: size, crop: crop,
                                   landing: CGPoint(x: 31 + origin.x + crop.midX,
                                                    y: 100 + origin.y + crop.midY)))
            }
        }
        add(.tomato, size: CGSize(width: 160, height: 75), origin: CGPoint(x: 42, y: 12), rects: [
            CGRect(x: 50.6, y: -0.4, width: 37.61, height: 24.67),
            CGRect(x: 122.6, y: 17.61, width: 37.66, height: 24.71),
            CGRect(x: -0.4, y: 31.6, width: 37.75, height: 24.74),
            CGRect(x: 62.44, y: 51.07, width: 37.82, height: 24.23),
        ])
        add(.basil, size: CGSize(width: 121, height: 54), origin: CGPoint(x: 40, y: 9), rects: [
            CGRect(x: 91.11, y: -0.4, width: 30.04, height: 17.09),
            CGRect(x: -0.4, y: 12.23, width: 30.3, height: 16.82),
            CGRect(x: 47.51, y: 36.61, width: 29.85, height: 17.53),
        ])
        add(.shrimp, size: CGSize(width: 150, height: 65), origin: CGPoint(x: 25, y: 19), rects: [
            CGRect(x: 57.7, y: -0.4, width: 27.9, height: 19.65),
            CGRect(x: -0.4, y: 13.27, width: 27.9, height: 19.65),
            CGRect(x: 121.7, y: 31.6, width: 27.9, height: 19.65),
            CGRect(x: 52.61, y: 45.62, width: 27.9, height: 19.65),
        ])
        add(.olive, size: CGSize(width: 104, height: 67), origin: CGPoint(x: 60, y: 10), rects: [
            CGRect(x: 17.51, y: -0.4, width: 12.5, height: 10.4),
            CGRect(x: 90.88, y: 19.6, width: 13.1, height: 9.95),
            CGRect(x: 64.42, y: 32.72, width: 12.29, height: 9.81),
            CGRect(x: -0.4, y: 58.08, width: 11.85, height: 9.31),
        ])
        // 새 원근 에셋이 없는 두 종류도 방 구성에서 빠지지 않도록 기존 그림을 사용한다.
        for character in [RoomCardCharacter.mushroom, .pineapple] where selected.contains(character) {
            pieces.append(Self(id: character.rawValue, asset: character.pizzaAssetName,
                               sourceSize: CGSize(width: 217, height: 122),
                               crop: CGRect(x: 0, y: 0, width: 217, height: 122),
                               landing: CGPoint(x: 139.5, y: 161)))
        }
        return pieces
    }
}

private struct ToppingLandingPose {
    static let cycleDuration = 5.8
    let offsetY: CGFloat
    let scaleX: CGFloat
    let scaleY: CGFloat

    init(time: TimeInterval, index: Int, landingY: CGFloat, reduceMotion: Bool) {
        guard !reduceMotion else {
            offsetY = 0; scaleX = 1; scaleY = 1
            return
        }
        let t = (time.isFinite ? max(0, time) : 0).truncatingRemainder(dividingBy: Self.cycleDuration)
        let delay = Double(index % 17) * 0.025
        let dropStart = 0.6 + delay
        let landedAt = dropStart + 0.65
        let liftStart = 3.2 + delay
        let liftEnd = liftStart + 1
        let baseHeight = Double(64 + (index * 7) % 22)
        // 떠 있는 배치만 아래쪽(110)을 기준으로 세로 1.6배 펼친다.
        // 안착 좌표는 유지하고, 위쪽 재료일수록 더 높이 떠 있게 한다.
        let floatingY = max(14, 110 + (Double(landingY) - baseHeight - 110) * 1.6)
        let height = Double(landingY) - floatingY
        let y: Double
        if t < dropStart {
            y = -height
        } else if t < landedAt {
            let p = (t - dropStart) / 0.65
            y = -height * (1 - p*p*p)
        } else if t < liftStart {
            // 안착 직후에만 작게 튀어 올랐다가 멈춘다.
            let bounce = min((t - landedAt) / 0.32, 1)
            y = bounce < 1 ? -3 * sin(.pi * bounce) : 0
        } else if t < liftEnd {
            let p = t - liftStart
            y = -height * p*p*(3 - 2*p)
        } else {
            y = -height
        }
        // 떠 있을 때의 작은 흔들림도 반복 경계에서 같은 위치로 이어진다.
        let hover = sin(t / Self.cycleDuration * .pi * 2) * 1.5
        offsetY = y + hover * min(1, abs(y) / height)
        let impactTime = t - landedAt
        let impact = (0...0.22).contains(impactTime) ? sin(.pi * impactTime / 0.22) : 0
        scaleX = 1 + 0.10 * impact
        scaleY = 1 - 0.14 * impact
    }
}
