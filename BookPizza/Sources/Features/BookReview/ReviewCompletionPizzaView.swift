import SwiftUI

/// 참여자 전원의 토핑을 얹은 측면 피자를 손 위에 올린 완독 축하 그림.
struct ReviewCompletionPizzaView: View {
    let toppings: [RoomCardCharacter]
    var backgroundColor: Color = .surfaceCanvas
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var eyesClosed = false

    var body: some View {
        let pieces = Array(PizzaToppingPiece.make(for: toppings).enumerated())
        return RoomIllustrationTimeline(cycleDuration: ToppingLandingPose.cycleDuration) { time, stopped in
            GeometryReader { geometry in
                let scale = min(geometry.size.width / 280, geometry.size.height / 370)
                ZStack(alignment: .topLeading) {
                    Image("dough-spinning-hand")
                        .resizable().scaledToFit()
                        .frame(width: 157, height: 157 * 244 / 205)
                        .overlay {
                            LinearGradient(
                                stops: [
                                    .init(color: backgroundColor.opacity(0), location: 0),
                                    .init(color: backgroundColor.opacity(0), location: 0.72),
                                    .init(color: backgroundColor, location: 1)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        }
                        .position(x: 140, y: 184)

                    Image("pizza-topping-dough-cheese")
                        .resizable().scaledToFit()
                        .frame(width: 217, height: 122)
                        .position(x: 139.5, y: 61)

                    ForEach(pieces, id: \.element.id) { index, piece in
                        let pose = ToppingLandingPose(time: time, index: index,
                                                      landingY: piece.landing.y, reduceMotion: stopped)
                        Image(piece.asset)
                            .resizable()
                            .frame(width: piece.sourceSize.width, height: piece.sourceSize.height)
                            .offset(x: piece.sourceSize.width / 2 - piece.crop.midX,
                                    y: piece.sourceSize.height / 2 - piece.crop.midY)
                            .frame(width: piece.crop.width, height: piece.crop.height)
                            .clipped()
                            .scaleEffect(x: pose.scaleX, y: pose.scaleY)
                            .position(x: piece.landing.x, y: piece.landing.y - 100 + pose.offsetY)
                    }

                    ZStack {
                        Image("pizza-sauce-eye-whites").resizable().scaledToFit()
                        Image("pizza-sauce-eye-pupils").resizable().scaledToFit()
                            .scaleEffect(x: 1, y: eyesClosed ? 0.08 : 1)
                    }
                    .frame(width: 46.2, height: 46.2 * 30 / 51)
                    .position(x: 139.5, y: 94)
                }
                // 떠오르는 토핑이 피자 위에서 보일 수 있도록 상단 공간을 확보한다.
                .offset(y: 90)
                .frame(width: 280, height: 370, alignment: .topLeading)
                .scaleEffect(scale, anchor: .topLeading)
                .offset(x: (geometry.size.width - 280 * scale) / 2,
                        y: (geometry.size.height - 370 * scale) / 2)
            }
        }
        .task(id: scenePhase == .active && !reduceMotion) {
            eyesClosed = false
            guard scenePhase == .active && !reduceMotion else { return }
            do {
                while !Task.isCancelled {
                    try await Task.sleep(for: .seconds(2.76))
                    withAnimation(.easeInOut(duration: 0.12)) { eyesClosed = true }
                    try await Task.sleep(for: .seconds(0.12))
                    withAnimation(.easeInOut(duration: 0.12)) { eyesClosed = false }
                    try await Task.sleep(for: .seconds(0.12))
                }
            } catch { eyesClosed = false }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("참여자 모두의 토핑을 얹은 피자를 손 위에 올린 완독 축하 그림")
    }
}
