import SwiftUI
import UIKit

extension ParticipantColor {
    /// 에셋에 지정된 참여자별 배경색과 투명도를 그대로 사용한다.
    var annotationBackgroundUIColor: UIColor {
        switch self {
        case .color1: return UIColor(Color.selectionCardCharacterTomato)
        case .color2: return UIColor(Color.selectionCardCharacterPineapple)
        case .color3: return UIColor(Color.selectionCardCharacterMushroom)
        case .color4: return UIColor(Color.selectionCardCharacterBasil)
        case .color5: return UIColor(Color.selectionCardCharacterShrimp)
        case .color6: return UIColor(Color.selectionCardCharacterOlive)
        case .color7: return .clear
        }
    }

    /// 글·펜·편집 핸들의 색상을 통일한다. 올리브·바질은 다크 본문 대비를 위한 전용 색상을 사용한다.
    var annotationUIColor: UIColor {
        if self == .color6 {
            return UIColor(named: "color-semantic/text-annotation-olive")!
        }
        if self == .color4 {
            return UIColor(named: "color-semantic/text-annotation-basil")!
        }
        return annotationSourceUIColor.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
    }

    /// 글 메모·PencilKit 획·말풍선 아이콘은 같은 라이트 팔레트를 사용한다.
    private var annotationSourceUIColor: UIColor {
        switch self {
        case .color1: return UIColor(Color.textCharacterTomato)
        case .color2: return UIColor(Color.textCharacterPineapple)
        case .color3: return UIColor(Color.textCharacterMushroom)
        case .color4: return UIColor(Color.textCharacterBasil)
        case .color5: return UIColor(Color.textCharacterShrimp)
        case .color6: return UIColor(Color.textCharacterOlive)
        // 현재 선택 가능한 캐릭터에 대응하지 않는 기존 값은 변경하지 않는다.
        case .color7: return UIColor(red: 0.69, green: 0.25, blue: 0.48, alpha: 1)
        }
    }
}
