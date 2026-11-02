import SwiftUI

/// 치즈 도우 위에 방 멤버의 토핑이 내려앉았다가 다시 떠오르는 반복 장면.
struct DoughToppingsView: View {
    let toppings: [RoomCardCharacter]
    private var pieces: [PizzaToppingPiece] { PizzaToppingPiece.make(for: toppings) }

    var body: some View {
        let preparedPieces = Array(pieces.enumerated())
        return RoomIllustrationTimeline(cycleDuration: ToppingLandingPose.cycleDuration) { time, stopped in
            GeometryReader { geometry in
                let scale = min(geometry.size.width / 280, geometry.size.height / 230) * 1.1
                ZStack(alignment: .topLeading) {
                    Image("pizza-topping-dough-cheese")
                        .resizable().scaledToFit()
                        .frame(width: 217, height: 122)
                        .position(x: 139.5, y: 161)
                    ForEach(preparedPieces, id: \.element.id) { index, piece in
                        let pose = ToppingLandingPose(time: time, index: index,
                                                      landingY: piece.landing.y, reduceMotion: stopped)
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
        add(.tomato, size: CGSize(width: 161, height: 90), origin: CGPoint(x: 28, y: 2.5), rects: [
            CGRect(x: 59.405, y: -0.4, width: 37.835, height: 21.607),
            CGRect(x: -0.4, y: 22.909, width: 37.835, height: 21.607),
            CGRect(x: 123.022, y: 22.967, width: 37.835, height: 21.607),
            CGRect(x: 19.571, y: 63.642, width: 37.835, height: 21.602),
            CGRect(x: 100.179, y: 68.468, width: 37.835, height: 21.607),
        ])
        add(.mushroom, size: CGSize(width: 132, height: 70), origin: CGPoint(x: 42.5, y: 12.5), rects: [
            CGRect(x: 21.626, y: -0.396, width: 33.861, height: 17.341),
            CGRect(x: 83.12, y: 4.699, width: 30.88, height: 20.128),
            CGRect(x: -0.4, y: 30.332, width: 32.713, height: 17.65),
            CGRect(x: 100.522, y: 32.293, width: 31.319, height: 17.715),
            CGRect(x: 43.935, y: 50.476, width: 31.258, height: 19.291),
        ])
        add(.shrimp, size: CGSize(width: 141, height: 76), origin: CGPoint(x: 38, y: 9.5), rects: [
            CGRect(x: 89.893, y: -0.4, width: 27.758, height: 15.813),
            CGRect(x: 18.362, y: 2.208, width: 28.21, height: 15.896),
            CGRect(x: 112.202, y: 30.725, width: 28.971, height: 16.475),
            CGRect(x: -0.4, y: 37.953, width: 28.516, height: 16.133),
            CGRect(x: 56.619, y: 58.993, width: 28.841, height: 16.7),
        ])
        add(.pineapple, size: CGSize(width: 147, height: 78), origin: CGPoint(x: 35, y: 8.5), rects: [
            CGRect(x: 52.507, y: -0.399, width: 28.919, height: 16.923),
            CGRect(x: 115.989, y: 14.917, width: 31.288, height: 17.379),
            CGRect(x: -0.4, y: 32.245, width: 30.645, height: 17.652),
            CGRect(x: 105.4, y: 51.592, width: 30.776, height: 17.308),
            CGRect(x: 45.024, y: 60.955, width: 29.121, height: 16.948),
        ])
        add(.basil, size: CGSize(width: 104, height: 56), origin: CGPoint(x: 56.5, y: 19.5), rects: [
            CGRect(x: 34.657, y: -0.4, width: 29.264, height: 18.059),
            CGRect(x: 74.946, y: 6.807, width: 28.687, height: 19.52),
            CGRect(x: -0.4, y: 16.337, width: 34.537, height: 14.39),
            CGRect(x: 17.232, y: 34.482, width: 29.123, height: 18.937),
            CGRect(x: 62.683, y: 36.247, width: 26.533, height: 19.171),
        ])
        add(.olive, size: CGSize(width: 70, height: 40), origin: CGPoint(x: 73.5, y: 27.5), rects: [
            CGRect(x: 11.462, y: 0.539, width: 16.65, height: 9.796),
            CGRect(x: 42.564, y: 0.988, width: 16.645, height: 9.797),
            CGRect(x: 51.567, y: 15.844, width: 16.65, height: 9.799),
            CGRect(x: 1.642, y: 17.642, width: 16.646, height: 9.799),
            CGRect(x: 27.014, y: 29.346, width: 16.645, height: 9.799),
        ])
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
        let delay = Double(index % 30) * 0.018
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
