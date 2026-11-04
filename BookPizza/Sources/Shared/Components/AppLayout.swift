import SwiftUI
import UIKit

/// 화면 너비와 독립적인 기기별 정책. iPad의 작은 창에도 기존 iPad 값을 유지한다.
enum AppLayout {
    static var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    /// 화면 바깥 여백. 카드 내부 여백은 각 컴포넌트가 관리한다.
    static var horizontalPadding: CGFloat { isPhone ? 20 : 32 }

    /// 하위 화면의 제목을 시스템 뒤로가기 버튼에 가깝게 배치한다.
    static func contentTopPadding(iPad: CGFloat) -> CGFloat {
        isPhone ? 12 : iPad
    }
}
