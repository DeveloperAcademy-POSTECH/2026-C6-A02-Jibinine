import SwiftUI

/// 프로세스가 시작할 때 한 번만 재생한다. 홈의 실제 좌표로 박스와 토핑을 인계한다.
@Observable
final class HomeLaunchState {
    var isPresenting = true
}

struct HomeLaunchTarget {
    let bounds: Anchor<CGRect>
    var diameter: CGFloat = 44
    var angle: Double = 0
}

struct HomeLaunchTargetsKey: PreferenceKey {
    static var defaultValue: [String: HomeLaunchTarget] { [:] }
    static func reduce(value: inout [String: HomeLaunchTarget], nextValue: () -> [String: HomeLaunchTarget]) {
        value.merge(nextValue(), uniquingKeysWith: { _, next in next })
    }
}

struct HomeLaunchSplash: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    let launch: HomeLaunchState
    let isReady: Bool
    let opensHome: Bool
    let targets: [String: HomeLaunchTarget]
    @State private var started = false
    @State private var lidOpen = false
    @State private var lidInFront = true
    @State private var releasedCount = 0
    @State private var settled = false
    @State private var docking = false
    @State private var revealing = false

    var body: some View {
        GeometryReader { geometry in
            let source = CGPoint(x: geometry.size.width / 2, y: geometry.size.height * 0.43)
            let width = min(190, geometry.size.width * 0.42)
            let destination = targets["box"].map { geometry[$0.bounds] }
            let boxWidth = docking ? (destination?.width ?? 44) : width
            let boxHeight = docking ? (destination?.height ?? 46) : width * 256 / 246
            let boxCenter = docking ? CGPoint(x: destination?.midX ?? 42, y: destination?.midY ?? 42) : source
            ZStack {
                Color.surfaceCanvas.opacity(revealing ? 0 : 1).ignoresSafeArea().zIndex(-1)
                // 닫힌 뚜껑이 실제로 회전한다. 토핑이 나오기 전 뒤로 넘긴 후 방출한다.
                PizzaBoxLid(angle: lidOpen ? -112 : 0, width: boxWidth)
                    .frame(width: boxWidth, height: boxHeight, alignment: .top)
                    .position(boxCenter)
                    .zIndex(lidInFront ? 3 : 0)
                Image(HomeAssets.emptyPizzaBoxBottom).resizable().scaledToFit()
                    .frame(width: boxWidth, height: boxWidth * 245 / 246)
                    .frame(width: boxWidth, height: boxHeight, alignment: .top)
                    .position(boxCenter)
                    .zIndex(1)
                ForEach(Array(RoomCardCharacter.homeDisplayOrder.enumerated()), id: \.element) { index, character in
                    let target = targets[character.rawValue]
                    let frame = target.map { geometry[$0.bounds] }
                    let released = index < releasedCount
                    let end = frame.map { CGPoint(x: $0.midX, y: $0.midY) } ?? source
                    let diameter = target?.diameter ?? 80
                    let packed = CGPoint(x: source.x + CGFloat(index % 3 - 1) * width * 0.24,
                                         y: source.y + (index < 3 ? -0.15 : 0.13) * width)
                    let spread = (CGFloat(index) - 2.5) * width * 0.2
                    let burst = CGPoint(x: source.x + spread,
                                        y: source.y - width * (index.isMultiple(of: 2) ? 0.55 : 0.8))
                    Image(character.assetName).resizable().scaledToFit()
                        .frame(width: diameter, height: diameter)
                        .rotationEffect(.degrees(settled ? (target?.angle ?? 0) : Double(index * 65 - 140)))
                        .scaleEffect(released ? 1 : min(1, width * 0.29 / diameter))
                        .position(settled ? end : (released ? burst : packed))
                        .zIndex(2)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .opacity((reduceMotion || voiceOverEnabled || !opensHome) && revealing ? 0 : 1)
            .task(id: isReady && (!opensHome || destination != nil)) {
                guard isReady, (!opensHome || destination != nil), !started else { return }
                started = true
                await play()
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(true)
        .accessibilityIdentifier("home.launchSplash")
    }

    @MainActor private func play() async {
        do {
            if reduceMotion || voiceOverEnabled || !opensHome {
                withAnimation(.easeOut(duration: 0.25)) { revealing = true }
                try await Task.sleep(for: .milliseconds(250))
            } else {
                // 준비 직후에도 닫힌 박스를 충분히 보여주고, 뚜껑이 열리는 과정을 먼저 읽게 한다.
                try await Task.sleep(for: .milliseconds(600))
                withAnimation(.easeInOut(duration: 0.75)) { lidOpen = true }
                try await Task.sleep(for: .milliseconds(450))
                lidInFront = false
                for count in 1...6 {
                    withAnimation(.easeOut(duration: 0.34)) { releasedCount = count }
                    try await Task.sleep(for: .milliseconds(65))
                }
                try await Task.sleep(for: .milliseconds(120))
                // 낙하와 박스 이동을 같은 프레임에서 시작한다.
                withAnimation(.easeIn(duration: 0.8)) { settled = true }
                withAnimation(.easeInOut(duration: 0.8)) { revealing = true; docking = true }
                try await Task.sleep(for: .milliseconds(350))
                lidInFront = true
                withAnimation(.easeInOut(duration: 0.35)) { lidOpen = false }
                try await Task.sleep(for: .milliseconds(550))
            }
            launch.isPresenting = false
        } catch {
            // 화면이 제거되거나 앱이 종료되는 중에는 다음 실행을 예약하지 않는다.
        }
    }
}
