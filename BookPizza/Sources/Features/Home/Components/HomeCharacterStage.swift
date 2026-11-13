import SwiftUI

/// 선택 전에는 여섯 컬러 캐릭터, 선택 후에는 컬러 한 개와 흰색 캐릭터를 고정 배치한다.
struct HomeCharacterStage: View {
    @Binding var selection: RoomCardCharacter?

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let diameter = min(width * 0.26, 330)
            ZStack {
                ForEach(Array(RoomCardCharacter.homeDisplayOrder.enumerated()), id: \.element) { index, character in
                    let isSelected = selection == character
                    let size = isSelected ? diameter * 1.12 : diameter
                    Button {
                        selection = isSelected ? nil : character
                    } label: {
                        Image(selection == nil || isSelected ? character.assetName : character.homeUnselectedAssetName)
                            .resizable().scaledToFit()
                            .frame(width: max(44, size), height: max(44, size))
                    }
                    .buttonStyle(.plain)
                    .rotationEffect(.degrees(rotation(for: index)))
                    .position(x: width * (CGFloat(index) / 5 * 0.92 + 0.04),
                              y: selection == nil ? geometry.size.height * 0.53 :
                                geometry.size.height * (isSelected ? 0.65 : 0.83))
                    .zIndex(isSelected ? 1 : 0)
                    .accessibilityLabel(character.homeContent.title)
                    .accessibilityValue(isSelected ? "선택됨" : "")
                    .accessibilityHint(isSelected ? "다시 누르면 선택을 해제해요." : "추천 책을 확인해요.")
                }
                if let selection {
                    speech(for: selection, width: width)
                        .zIndex(2)
                }
            }
        }
    }

    private func rotation(for index: Int) -> Double {
        [-20, 25, -15, -65, -30, 20][index]
    }

    private func speech(for character: RoomCardCharacter, width: CGFloat) -> some View {
        let index = RoomCardCharacter.homeDisplayOrder.firstIndex(of: character) ?? 0
        let characterX = CGFloat(index) / 5 * 0.92 + 0.04
        let isOnRight = characterX > 0.5
        let bubbleWidth = min(230, max(160, width * 0.22))
        let characterDiameter = min(width * 0.26, 330)
        let center = width * characterX + (isOnRight ? -1 : 1) * (characterDiameter * 0.45 + bubbleWidth * 0.4)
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
        .position(x: min(max(center, bubbleWidth / 2 + 12), width - bubbleWidth / 2 - 12), y: 58)
        .allowsHitTesting(false)
    }

    private var tail: some View {
        Image("home-speech-tail").renderingMode(.template).resizable().scaledToFit()
            .frame(width: 12, height: 18)
    }
}
