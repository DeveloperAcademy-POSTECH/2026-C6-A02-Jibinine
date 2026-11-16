import SwiftUI

/// Figma의 Color: Semantic / Light·Dark 토큰입니다.
/// 각 시맨틱 에셋은 화면 모드에 맞는 색상과 투명도를 제공합니다.
/// 예: Text("안녕하세요").foregroundStyle(Color.textPrimary)
extension Color {
    /// 모드와 관계없이 라이트 기준 브랜드 갈색을 유지하는 강조 요소.
    static let brandBrown = Color("color-primitive/brown-600")

    // MARK: - Overlay
    static let overlayScrim = Color("color-semantic/overlay-scrim")

    static let surfaceBookCover = Color("color-semantic/surface-book-cover")
    static let surfaceReadingControls = Color("color-semantic/surface-reading-controls")
    static let surfaceDiscussionInset = Color("color-semantic/surface-discussion-inset")
    static let textReading = Color("color-semantic/text-reading")
    static let textReadingControls = Color("color-semantic/text-reading-controls")
    static let iconNotificationBadge = Color("color-semantic/icon-notification-badge")

    // MARK: - Surface
    // 화면 배경(common150) 위 입력창·카드는 common200, 카드 안 입력창은 common300으로 구분한다.
    static let surfaceInput = Color("color-semantic/surface-input")
    static let surfaceInputOnCard = Color("color-semantic/surface-input-on-card")
    static let surfaceCanvas = Color("color-semantic/surface-canvas")
    static let surfaceCard = Color("color-semantic/surface-card")
    static let surfaceEmphasized = Color("color-semantic/surface-emphasized")
    static let surfaceReadingBackground = Color("color-semantic/surface-reading-background")

    static let surfaceCharacterTomato = Color("color-semantic/surface-character-tomato")
    static let surfaceCharacterBasil = Color("color-semantic/surface-character-basil")
    static let surfaceCharacterMushroom = Color("color-semantic/surface-character-mushroom")
    static let surfaceCharacterOlive = Color("color-semantic/surface-character-olive")
    static let surfaceCharacterShrimp = Color("color-semantic/surface-character-shrimp")
    static let surfaceCharacterPineapple = Color("color-semantic/surface-character-pineapple")

    // MARK: - Action
    static let actionPrimaryBackground = Color("color-semantic/action-primary-background")
    static let actionSecondaryBackground = Color("color-semantic/action-secondary-background")
    static let actionRoomEntryBackground = Color("color-semantic/action-room-entry-background")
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
    static let illustrationLogo = Color("color-semantic/illustration-logo")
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

    static let illustrationPencil = Color("color-semantic/illustration-pencil")
    static let illustrationPencilShade = Color("color-semantic/illustration-pencil-shade")
    static let illustrationTomatoUnselected = Color("color-semantic/illustration-tomato-unselected")
    static let illustrationTomatoUnselectedShade = Color("color-semantic/illustration-tomato-unselected-shade")
    static let illustrationMozzarellaUnselected = Color("color-semantic/illustration-mozzarella-unselected")
    static let illustrationBasilUnselected = Color("color-semantic/illustration-basil-unselected")
    static let illustrationMushroomUnselected = Color("color-semantic/illustration-mushroom-unselected")
    static let illustrationMushroomUnselectedShade = Color("color-semantic/illustration-mushroom-unselected-shade")
    static let illustrationOliveUnselected = Color("color-semantic/illustration-olive-unselected")
    static let illustrationOliveUnselectedShade = Color("color-semantic/illustration-olive-unselected-shade")
    static let illustrationShrimpUnselected = Color("color-semantic/illustration-shrimp-unselected")
    static let illustrationShrimpUnselectedShade = Color("color-semantic/illustration-shrimp-unselected-shade")
    static let illustrationPineappleUnselected = Color("color-semantic/illustration-pineapple-unselected")
    static let illustrationPineappleUnselectedShade = Color("color-semantic/illustration-pineapple-unselected-shade")

    // MARK: - Shadow
    static let shadowCard = Color("color-semantic/shadow-card")
    static let shadowBookButton = Color("color-semantic/shadow-book-button")
    static let shadowFloatingButton = Color("color-semantic/shadow-floating-button")

    static let shadowReadingOverlay = Color("color-semantic/shadow-reading-overlay")

    // MARK: - 이전 이름 호환
    // 캐릭터 cheese 토큰은 pineapple로, 일러스트 cheese 토큰은 mozzarella로 변경되었습니다.
    static let selectionCardCharacterCheese = selectionCardCharacterPineapple
    static let selectionChipCheeseBackground = selectionChipPineappleBackground
    static let textCharacterCheese = textCharacterPineapple
    static let illustrationCheeseBase = illustrationMozzarellaBase
    static let illustrationCheeseShade = illustrationMozzarellaShade
}
