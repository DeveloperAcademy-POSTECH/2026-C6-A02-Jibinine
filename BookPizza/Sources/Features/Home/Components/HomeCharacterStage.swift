import SwiftUI

/// 선택 전에는 여섯 컬러 캐릭터, 선택 후에는 컬러 한 개와 흰색 캐릭터를 고정 배치한다.
struct HomeCharacterStage: View {
    @Binding var selection: RoomCardCharacter?
    var isActive = true
    var preservesPositions = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var motion = HomeCharacterMotionController()

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let diameter = min(width * 0.26, 330)
            ZStack {
                ForEach(Array(RoomCardCharacter.homeDisplayOrder.enumerated()), id: \.element) { index, character in
                    let isSelected = selection == character
                    let size = isSelected && !preservesPositions ? diameter * 1.12 : diameter
                    Button {
                        selection = isSelected ? nil : character
                    } label: {
                        Image(selection == nil || isSelected ? character.assetName : character.homeUnselectedAssetName)
                            .resizable().scaledToFit()
                            .frame(width: max(44, size), height: max(44, size))
                    }
                    .buttonStyle(.plain)
                    .rotationEffect(.degrees(displayAngle(for: index)))
                    .position(position(for: index, in: geometry.size, isSelected: isSelected))
                    .zIndex(isSelected ? 1 : 0)
                    .accessibilityLabel(character.homeContent.title)
                    .accessibilityValue(isSelected ? "선택됨" : "")
                    .accessibilityHint(isSelected ? "다시 누르면 선택을 해제해요." : "추천 책을 확인해요.")
                }
                if let selection {
                    speech(for: selection, in: geometry.size)
                        .zIndex(2)
                        .id(selection)
                        .transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.88), value: selection)
            .onAppear { synchronizeMotion(in: geometry.size) }
            .onChange(of: geometry.size) { synchronizeMotion(in: geometry.size) }
            .onChange(of: selection) { synchronizeMotion(in: geometry.size) }
            .onChange(of: isActive) { synchronizeMotion(in: geometry.size) }
            .onChange(of: scenePhase) { synchronizeMotion(in: geometry.size) }
            .onChange(of: reduceMotion) { synchronizeMotion(in: geometry.size) }
        }
        .onDisappear { motion.stop() }
    }

    private func synchronizeMotion(in size: CGSize) {
        if selection == nil && isActive && scenePhase == .active && !reduceMotion {
            motion.start(in: size)
        } else {
            motion.stop()
            if preservesPositions { motion.resize(in: size) }
        }
    }

    private func position(for index: Int, in size: CGSize, isSelected: Bool) -> CGPoint {
        if (selection == nil || preservesPositions) && !reduceMotion && motion.bodies.indices.contains(index) {
            return motion.bodies[index].position
        }
        return CGPoint(x: size.width * (CGFloat(index) / 5 * 0.92 + 0.04),
                       y: selection == nil || preservesPositions ? size.height * 0.53 : size.height * (isSelected ? 0.65 : 0.83))
    }

    private func displayAngle(for index: Int) -> Double {
        let fixed = rotation(for: index)
        guard !reduceMotion, motion.bodies.indices.contains(index) else { return fixed }
        let current = motion.bodies[index].angle
        guard selection != nil && !preservesPositions else { return current }
        // 여러 바퀴 굴렀어도 고정 자세까지는 가장 짧은 방향으로 회전한다.
        return fixed + ((current - fixed) / 360).rounded() * 360
    }

    private func rotation(for index: Int) -> Double {
        [-20, 25, -15, -65, -30, 20][index]
    }

    private func speech(for character: RoomCardCharacter, in size: CGSize) -> some View {
        let width = size.width
        let index = RoomCardCharacter.homeDisplayOrder.firstIndex(of: character) ?? 0
        let characterPosition = position(for: index, in: size, isSelected: true)
        let isOnRight = characterPosition.x > width / 2
        let bubbleWidth = min(230, max(160, width * 0.22))
        let characterDiameter = min(width * 0.26, 330)
        let center = characterPosition.x + (isOnRight ? -1 : 1) * (characterDiameter * 0.45 + bubbleWidth * 0.4)
        return HStack(spacing: -3) {
            if !isOnRight { tail.flipsForRightToLeftLayoutDirection(false).rotationEffect(.degrees(180)) }
            Text(character.homeContent.speech)
                .font(.custom("GriunMyoeunHeullim-Regular", size: 18.5, relativeTo: .body))
                .foregroundStyle(Color.textOnAccent)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20).padding(.vertical, 14)
                .frame(width: bubbleWidth)
                .background(character.homeAccentColor, in: RoundedRectangle(cornerRadius: 40))
            if isOnRight { tail }
        }
        .foregroundStyle(character.homeAccentColor)
        .fixedSize(horizontal: false, vertical: true)
        .position(x: min(max(center, bubbleWidth / 2 + 12), width - bubbleWidth / 2 - 12),
                  y: preservesPositions ? min(size.height - 48, max(48, characterPosition.y - characterDiameter * 0.7)) : 58)
        .allowsHitTesting(false)
    }

    private var tail: some View {
        Image("home-speech-tail").renderingMode(.template).resizable().scaledToFit()
            .frame(width: 12, height: 18)
    }
}
