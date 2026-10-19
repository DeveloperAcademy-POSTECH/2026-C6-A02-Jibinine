import UIKit

extension ParticipantColor {
    /// 방의 참여자 색상 값을 텍스트·펜·편집 핸들에 사용할 UIKit 색으로 변환한다.
    var annotationUIColor: UIColor {
        switch self {
        case .color1: return UIColor(red: 0.72, green: 0.20, blue: 0.19, alpha: 1)
        case .color2: return UIColor(red: 0.17, green: 0.39, blue: 0.72, alpha: 1)
        case .color3: return UIColor(red: 0.19, green: 0.48, blue: 0.30, alpha: 1)
        case .color4: return UIColor(red: 0.56, green: 0.29, blue: 0.68, alpha: 1)
        case .color5: return UIColor(red: 0.65, green: 0.35, blue: 0.10, alpha: 1)
        case .color6: return UIColor(red: 0.09, green: 0.46, blue: 0.49, alpha: 1)
        case .color7: return UIColor(red: 0.69, green: 0.25, blue: 0.48, alpha: 1)
        }
    }
}
