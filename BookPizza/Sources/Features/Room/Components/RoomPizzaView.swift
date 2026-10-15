//
//  RoomPizzaView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/13/26.
//

import SwiftUI

/// 해당 방에서 선택한 토핑으로 피자를 합성하고, 읽은 비율만큼 색을 채운다.
struct RoomPizzaView: View {
    let roomId: String
    let toppings: [RoomCardCharacter]
    let progress: Double?

    var body: some View {
        ZStack {
            if normalizedProgress < 1 {
                pizza
                    .compositingGroup()
                    .grayscale(1)
                    .opacity(0.4)
            }

            if normalizedProgress == 1 {
                pizza
            } else if normalizedProgress > 0 {
                pizza
                    .mask(RoomPizzaProgressSector(progress: normalizedProgress))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private var pizza: some View {
        ZStack {
            pizzaLayer("whole-pizza-dough")

            ForEach(orderedToppings, id: \.rawValue) { topping in
                pizzaLayer(topping.pizzaAssetName)
            }
        }
    }

    private func pizzaLayer(_ assetName: String) -> some View {
        Image(assetName)
            .renderingMode(.original)
            .resizable()
            .scaledToFit()
    }

    private var orderedToppings: [RoomCardCharacter] {
        var used: Set<RoomCardCharacter> = []
        return toppings.filter { used.insert($0).inserted }.sorted { lhs, rhs in
            let leftRank = toppingRank(lhs)
            let rightRank = toppingRank(rhs)
            return leftRank == rightRank
                ? lhs.rawValue < rhs.rawValue
                : leftRank < rightRank
        }
    }

    private func toppingRank(_ topping: RoomCardCharacter) -> UInt64 {
        // FNV-1a: 앱을 다시 실행해도 같은 방의 겹침 순서는 유지한다.
        // 각 토핑에 독립적인 순위를 줘서 참여자가 바뀌어도 기존 상대 순서를 보존한다.
        let prime: UInt64 = 1_099_511_628_211
        var rank: UInt64 = 14_695_981_039_346_656_037
        for byte in roomId.utf8 {
            rank = (rank ^ UInt64(byte)) &* prime
        }
        rank = (rank ^ 0) &* prime
        for byte in topping.rawValue.utf8 {
            rank = (rank ^ UInt64(byte)) &* prime
        }
        return rank
    }

    private var normalizedProgress: Double {
        guard let progress, progress.isFinite else { return 0 }
        return min(max(progress, 0), 1)
    }
}

/// 12시 방향에서 시작해 중심을 꼭짓점으로 시계 방향으로 채우는 부채꼴.
private nonisolated struct RoomPizzaProgressSector: Shape {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard progress.isFinite, progress > 0 else { return Path() }
        guard progress < 1 else { return Path(rect) }

        let center = CGPoint(x: rect.midX, y: rect.midY)
        // 도우의 울퉁불퉁한 외곽도 보존하도록 마스크는 캔버스 모서리까지 덮는다.
        let radius = hypot(rect.width, rect.height) / 2
        var path = Path()
        path.move(to: center)
        path.addLine(to: CGPoint(x: center.x, y: center.y - radius))
        path.addArc(
            center: center,
            radius: radius,
            startAngle: .degrees(-90),
            endAngle: .degrees(-90 + progress * 360),
            clockwise: false
        )
        path.closeSubpath()
        return path
    }
}
