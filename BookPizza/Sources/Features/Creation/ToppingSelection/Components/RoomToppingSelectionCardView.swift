//
//  RoomToppingSelectionCardView.swift
//  BookPizza
//

import SwiftUI

/// 방 입장과 설정의 토핑 상태 선택 카드
struct RoomToppingSelectionCardView: View {
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.voiceOverLocalization) private var voiceOver
    enum State {
        case available
        case selected
        case unavailable
    }

    let character: RoomCardCharacter
    let state: State
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: Layout.contentSpacing) {
                Image(character.assetName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: (windowLayout.usesCompactLayout ? 40 : 80), height: (windowLayout.usesCompactLayout ? 40 : 80))
                    .saturation(state == .unavailable ? 0 : 1)
                    .colorMultiply(
                        state == .unavailable
                            ? Color.selectionCharacterFillUnavailable
                            : .white
                    )

                characterChip
            }
            .frame(maxWidth: .infinity, minHeight: (windowLayout.usesCompactLayout ? 112 : 174))
            .background(selectionBackground, in: .rect(cornerRadius: Layout.cornerRadius))
            .contentShape(.rect(cornerRadius: Layout.cornerRadius))
        }
        .buttonStyle(.plain)
        .disabled(state == .unavailable)
        .accessibilityLabel(voiceOver("creation.topping.card", "\(character.nickname) 토핑"))
        .accessibilityValue(accessibilityValue)
        .accessibilityHint(state == .selected ? voiceOver("creation.topping.clearHint", "다시 선택하면 선택이 해제돼요.") : "")
        .accessibilityAddTraits(state == .selected ? .isSelected : [])
    }

    private var characterChip: some View {
        HStack(spacing: Layout.chipSpacing) {
            Image("painting")
                .resizable()
                .renderingMode(.template)
                .scaledToFit()
                .frame(width: Layout.chipIconSize, height: Layout.chipIconSize)

            Text(character.nickname)
                .font(Font.Pretendard.label)
        }
        .foregroundStyle(chipForeground)
        .padding(.horizontal, Layout.chipHorizontalPadding)
        .padding(.vertical, Layout.chipVerticalPadding)
        .background(chipBackground, in: .capsule)
    }

    private var selectionBackground: Color {
        guard state == .selected else { return .clear }

        switch character {
        case .tomato: return .selectionCardCharacterTomato
        case .pineapple: return .selectionCardCharacterPineapple
        case .mushroom: return .selectionCardCharacterMushroom
        case .basil: return .selectionCardCharacterBasil
        case .shrimp: return .selectionCardCharacterShrimp
        case .olive: return .selectionCardCharacterOlive
        }
    }

    private var chipBackground: Color {
        guard state == .selected else { return .selectionChipBackgroundDefault }

        switch character {
        case .tomato: return .selectionChipTomatoBackground
        case .pineapple: return .selectionChipPineappleBackground
        case .mushroom: return .selectionChipMushroomBackground
        case .basil: return .selectionChipBasilBackground
        case .shrimp: return .selectionChipShrimpBackground
        case .olive: return .selectionChipOliveBackground
        }
    }

    private var chipForeground: Color {
        if state == .unavailable {
            return .selectionCharacterDetailUnavailable
        }
        guard state == .selected else { return .textOnAccent }

        switch character {
        case .tomato: return .textCharacterTomato
        case .pineapple: return .textCharacterPineapple
        case .mushroom: return .textCharacterMushroom
        case .basil: return .textCharacterBasil
        case .shrimp: return .textCharacterShrimp
        case .olive: return .textCharacterOlive
        }
    }

    private var accessibilityValue: String {
        switch state {
        case .available: voiceOver("creation.topping.available", "선택 가능")
        case .selected: ""
        case .unavailable: voiceOver("creation.topping.unavailable", "다른 참여자가 사용 중")
        }
    }
}

private extension RoomToppingSelectionCardView {
    enum Layout {
        static let contentSpacing: CGFloat = 12
        static let cornerRadius: CGFloat = 16
        static let chipSpacing: CGFloat = 4
        static let chipHorizontalPadding: CGFloat = 12
        static let chipVerticalPadding: CGFloat = 8
        static let chipIconSize: CGFloat = 18
    }
}

#Preview("States") {
    HStack(spacing: 16) {
        RoomToppingSelectionCardView(character: .tomato, state: .available) {}
        RoomToppingSelectionCardView(character: .pineapple, state: .selected) {}
        RoomToppingSelectionCardView(character: .mushroom, state: .unavailable) {}
    }
}
