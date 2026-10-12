import SwiftUI

/// Figma의 Color: Semantic / Light 토큰입니다.
/// primitive를 참조하는 색은 기존 컬러 에셋을 재사용합니다.
/// 예: Text("안녕하세요").foregroundStyle(Color.textPrimary)
extension Color {
    // MARK: - Overlay
    static let overlayScrim = Color("color-semantic/overlay-scrim")

    // MARK: - Surface
    static let surfaceInput = Color("color-primitive/common-150")
    static let surfaceCanvas = Color("color-primitive/common-100")
    static let surfaceCard = Color("color-primitive/common-150")
    static let surfaceEmphasized = Color("color-primitive/common-050")

    // MARK: - Action
    static let actionPrimaryBackground = Color("color-primitive/brown-600")
    static let actionSecondaryBackground = Color("color-primitive/brown-400")
    static let actionDisabledBackground = Color("color-primitive/common-400")

    // MARK: - Selection
    static let selectionBookBackgroundSelected = Color("color-semantic/selection-book-background-selected")
    static let selectionTabBackgroundSelected = Color("color-semantic/selection-tab-background-selected")
    static let selectionTabTextDefault = Color("color-primitive/brown-300")
    static let selectionCardBackgroundDefault = Color("color-primitive/common-300")
    static let selectionCardBackgroundSelected = Color("color-primitive/brown-600")
    static let selectionCardCharacterTomato = Color("color-semantic/selection-card-character-tomato")
    static let selectionCardCharacterCheese = Color("color-semantic/selection-card-character-cheese")
    static let selectionCardCharacterBasil = Color("color-semantic/selection-card-character-basil")
    static let selectionCardCharacterOlive = Color("color-primitive/blue-050-a30")
    static let selectionCardCharacterMushroom = Color("color-semantic/selection-card-character-mushroom")
    static let selectionCardCharacterShrimp = Color("color-semantic/selection-card-character-shrimp")
    static let selectionCardTextDefault = Color("color-primitive/common-900")
    static let selectionCardTextSelected = Color("color-primitive/common-100")
    static let selectionChipTomatoBackground = Color("color-primitive/red-100")
    static let selectionChipCheeseBackground = Color("color-primitive/yellow-300")
    static let selectionChipBasilBackground = Color("color-primitive/green-100")
    static let selectionChipOliveBackground = Color("color-primitive/blue-050")
    static let selectionChipMushroomBackground = Color("color-primitive/brown-200")
    static let selectionChipShrimpBackground = Color("color-primitive/coral-300")
    static let selectionChipBackgroundDefault = Color("color-primitive/common-300")

    // MARK: - Text
    static let textPrimary = Color("color-primitive/common-900")
    static let textSecondary = Color("color-primitive/common-500")
    static let textTertiary = Color("color-primitive/common-400")
    static let textOnAccent = Color("color-primitive/common-100")
    static let textAccent = Color("color-primitive/brown-600")
    static let textAccentMuted = Color("color-primitive/brown-400")
    static let textError = Color("color-primitive/red-500")
    static let textCharacterTomato = Color("color-primitive/red-500")
    static let textCharacterCheese = Color("color-primitive/yellow-600")
    static let textCharacterBasil = Color("color-primitive/green-500")
    static let textCharacterMushroom = Color("color-primitive/brown-500")
    static let textCharacterOlive = Color("color-primitive/blue-500")
    static let textCharacterShrimp = Color("color-primitive/coral-600")

    // MARK: - Border
    static let borderPrimary = Color("color-primitive/common-500")
    static let borderSubtle = Color("color-primitive/common-400")
    static let borderList = Color("color-primitive/common-200")
    static let borderError = Color("color-primitive/red-500")

    // MARK: - Icon
    static let iconPrimary = Color("color-primitive/common-900")
    static let iconSecondary = Color("color-primitive/common-400")
    static let iconAccent = Color("color-primitive/brown-600")
    static let iconAccentMuted = Color("color-primitive/brown-400")
    static let iconOnAccent = Color("color-primitive/common-100")
    static let iconError = Color("color-primitive/red-500")

    // MARK: - Illustration
    static let illustrationTomatoBase = Color("color-primitive/red-500")
    static let illustrationCheeseBase = Color("color-primitive/yellow-400")
    static let illustrationCheeseShade = Color("color-primitive/yellow-500")
    static let illustrationBasilBase = Color("color-primitive/green-500")
    static let illustrationMushroomBase = Color("color-primitive/brown-400")
    static let illustrationMushroomShade = Color("color-primitive/brown-600")
    static let illustrationOliveBase = Color("color-primitive/blue-500")
    static let illustrationOliveShade = Color("color-primitive/blue-600")
    static let illustrationDoughBase = Color("color-primitive/cream-300")
    static let illustrationShrimpBase = Color("color-primitive/coral-500")
    static let illustrationShrimpShade = Color("color-primitive/coral-600")
    static let illustrationPineappleBase = Color("color-primitive/yellow-600")

    // MARK: - Shadow
    static let shadowCard = Color("color-semantic/shadow-card")
    static let shadowBookButton = Color("color-semantic/shadow-book-button")
    static let shadowFloatingButton = Color("color-semantic/shadow-floating-button")
}
