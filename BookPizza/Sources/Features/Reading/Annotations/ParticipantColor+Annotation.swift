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

    /// 토핑 선택의 참여자 매핑에 맞춰 공용 text/character 색상을 텍스트·펜·편집 핸들에 사용한다.
    var annotationUIColor: UIColor {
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
