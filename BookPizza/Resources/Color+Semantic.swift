import SwiftUI

/// Figma의 Color: Semantic 라이트·다크 토큰입니다.
/// 각 시맨틱 에셋은 화면의 컬러 모드에 맞는 색상과 투명도를 제공합니다.
/// 예: Text("안녕하세요").foregroundStyle(Color.textPrimary)
extension Color {
    // MARK: - Overlay
    static let overlayScrim = Color("color-semantic/overlay-scrim")

    // MARK: - Surface
    static let surfaceInput = Color("color-semantic/surface-input")
    static let surfaceCanvas = Color("color-semantic/surface-canvas")
    static let surfaceCard = Color("color-semantic/surface-card")
    static let surfaceEmphasized = Color("color-semantic/surface-emphasized")
    static let surfaceReadingBackground = Color("color-semantic/surface-reading-background")

    // MARK: - Action
    static let actionPrimaryBackground = Color("color-semantic/action-primary-background")
    static let actionSecondaryBackground = Color("color-semantic/action-secondary-background")
    static let actionDisabledBackground = Color("color-semantic/action-disabled-background")

    // MARK: - Selection
    static let selectionBookBackgroundSelected = Color("color-semantic/selection-book-background-selected")
    static let selectionTabBackgroundSelected = Color("color-semantic/selection-tab-background-selected")
    static let selectionTabTextDefault = Color("color-semantic/selection-tab-text-default")
    static let selectionCardBackgroundDefault = Color("color-semantic/selection-card-background-default")
    static let selectionCardBackgroundSelected = Color("color-semantic/selection-card-background-selected")
    static let selectionCardCharacterTomato = Color("color-semantic/selection-card-character-tomato")
    static let selectionCardCharacterPineapple = Color("color-semantic/selection-card-character-pineapple")
    static let selectionCardCharacterBasil = Color("color-semantic/selection-card-character-basil")
    static let selectionCardCharacterOlive = Color("color-semantic/selection-card-character-olive")
    static let selectionCardCharacterMushroom = Color("color-semantic/selection-card-character-mushroom")
    static let selectionCardCharacterShrimp = Color("color-semantic/selection-card-character-shrimp")
    static let selectionCardTextDefault = Color("color-semantic/selection-card-text-default")
    static let selectionCardTextSelected = Color("color-semantic/selection-card-text-selected")
    static let selectionChipTomatoBackground = Color("color-semantic/selection-chip-tomato-background")
    static let selectionChipPineappleBackground = Color("color-semantic/selection-chip-pineapple-background")
    static let selectionChipBasilBackground = Color("color-semantic/selection-chip-basil-background")
    static let selectionChipOliveBackground = Color("color-semantic/selection-chip-olive-background")
    static let selectionChipMushroomBackground = Color("color-semantic/selection-chip-mushroom-background")
    static let selectionChipShrimpBackground = Color("color-semantic/selection-chip-shrimp-background")
    static let selectionChipBackgroundDefault = Color("color-semantic/selection-chip-background-default")
    static let selectionCharacterFillUnavailable = Color("color-semantic/selection-character-fill-unavailable")
    static let selectionCharacterDetailUnavailable = Color("color-semantic/selection-character-detail-unavailable")

    // MARK: - Text
    static let textPrimary = Color("color-semantic/text-primary")
    static let textSecondary = Color("color-semantic/text-secondary")
    static let textTertiary = Color("color-semantic/text-tertiary")
    static let textOnAccent = Color("color-semantic/text-on-accent")
    static let textAccent = Color("color-semantic/text-accent")
    static let textAccentMuted = Color("color-semantic/text-accent-muted")
    static let textError = Color("color-semantic/text-error")
    static let textCharacterTomato = Color("color-semantic/text-character-tomato")
    static let textCharacterPineapple = Color("color-semantic/text-character-pineapple")
    static let textCharacterBasil = Color("color-semantic/text-character-basil")
    static let textCharacterMushroom = Color("color-semantic/text-character-mushroom")
    static let textCharacterOlive = Color("color-semantic/text-character-olive")
    static let textCharacterShrimp = Color("color-semantic/text-character-shrimp")

    // MARK: - Border
    static let borderPrimary = Color("color-semantic/border-primary")
    static let borderSubtle = Color("color-semantic/border-subtle")
    static let borderList = Color("color-semantic/border-list")
    static let borderError = Color("color-semantic/border-error")

    // MARK: - Icon
    static let iconPrimary = Color("color-semantic/icon-primary")
    static let iconSecondary = Color("color-semantic/icon-secondary")
    static let iconAccent = Color("color-semantic/icon-accent")
    static let iconAccentMuted = Color("color-semantic/icon-accent-muted")
    static let iconOnAccent = Color("color-semantic/icon-on-accent")
    static let iconError = Color("color-semantic/icon-error")

    // MARK: - Illustration
    static let illustrationTomatoBase = Color("color-semantic/illustration-tomato-base")
    static let illustrationTomatoLeaf = Color("color-semantic/illustration-tomato-leaf")
    static let illustrationMozzarellaBase = Color("color-semantic/illustration-mozzarella-base")
    static let illustrationMozzarellaShade = Color("color-semantic/illustration-mozzarella-shade")
    static let illustrationBasilBase = Color("color-semantic/illustration-basil-base")
    static let illustrationMushroomBase = Color("color-semantic/illustration-mushroom-base")
    static let illustrationMushroomShade = Color("color-semantic/illustration-mushroom-shade")
    static let illustrationOliveBase = Color("color-semantic/illustration-olive-base")
    static let illustrationOliveShade = Color("color-semantic/illustration-olive-shade")
    static let illustrationDoughBase = Color("color-semantic/illustration-dough-base")
    static let illustrationDoughCrust = Color("color-semantic/illustration-dough-crust")
    static let illustrationShrimpBase = Color("color-semantic/illustration-shrimp-base")
    static let illustrationShrimpShade = Color("color-semantic/illustration-shrimp-shade")
    static let illustrationPineappleBase = Color("color-semantic/illustration-pineapple-base")
    static let illustrationPineappleShade = Color("color-semantic/illustration-pineapple-shade")
    static let illustrationPizzaCheeseBase = Color("color-semantic/illustration-pizza-cheese-base")
    static let illustrationPizzaCheeseShade = Color("color-semantic/illustration-pizza-cheese-shade")

    // MARK: - Shadow
    static let shadowCard = Color("color-semantic/shadow-card")
    static let shadowBookButton = Color("color-semantic/shadow-book-button")
    static let shadowFloatingButton = Color("color-semantic/shadow-floating-button")

    // MARK: - 이전 이름 호환
    // 캐릭터 cheese 토큰은 pineapple로, 일러스트 cheese 토큰은 mozzarella로 변경되었습니다.
    static let selectionCardCharacterCheese = selectionCardCharacterPineapple
    static let selectionChipCheeseBackground = selectionChipPineappleBackground
    static let textCharacterCheese = textCharacterPineapple
    static let illustrationCheeseBase = illustrationMozzarellaBase
    static let illustrationCheeseShade = illustrationMozzarellaShade
}
