import SwiftUI
import UIKit

/// 필기 입력 등 실제 기기에 따라 정해야 하는 정책. 창 크기에 따른 배치는 AppWindowLayout을 사용한다.
enum AppLayout {
    static var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    /// 화면 바깥 여백. 카드 내부 여백은 각 컴포넌트가 관리한다.
    static var horizontalPadding: CGFloat { isPhone ? 20 : 32 }

    /// 하위 화면의 제목을 시스템 뒤로가기 버튼에 가깝게 배치한다.
    static func contentTopPadding(iPad: CGFloat) -> CGFloat {
        isPhone ? 12 : iPad
    }
}

/// 현재 화면에 주어진 너비로 배치를 정한다. 기기 종류와 독립적이므로 iPad의 작은 창에도 사용할 수 있다.
struct AppWindowLayout {
    let width: CGFloat

    static let compactWidth: CGFloat = 650
    var isCompact: Bool { width < Self.compactWidth }
    var usesCompactLayout: Bool { AppLayout.isPhone || isCompact }

    func contentTopPadding(iPad: CGFloat) -> CGFloat {
        usesCompactLayout ? 12 : iPad
    }
    var horizontalPadding: CGFloat { AppLayout.isPhone || isCompact ? 20 : 32 }
}

private struct AppWindowLayoutKey: EnvironmentKey {
    // 아직 적용하지 않은 화면은 기존 기기별 여백을 유지한다.
    static let defaultValue = AppWindowLayout(width: .infinity)
}

extension EnvironmentValues {
    var appWindowLayout: AppWindowLayout {
        get { self[AppWindowLayoutKey.self] }
        set { self[AppWindowLayoutKey.self] = newValue }
    }
}

/// UIScreen 대신 현재 화면의 실제 공간을 측정한다. 창을 조절해도 화면의 상태를 새로 만들지 않는다.
struct AppLayoutReader<Content: View>: View {
    @ViewBuilder let content: (AppWindowLayout) -> Content

    var body: some View {
        GeometryReader { geometry in
            let layout = AppWindowLayout(width: geometry.size.width)
            content(layout)
                .environment(\.appWindowLayout, layout)
        }
    }
}
