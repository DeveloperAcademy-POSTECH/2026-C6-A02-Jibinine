import SwiftUI
import UIKit

private struct DuoDeviceKey: EnvironmentKey {
    static let defaultValue = false
}

private struct DuoFoldedKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var isDuoDevice: Bool {
        get { self[DuoDeviceKey.self] }
        set { self[DuoDeviceKey.self] = newValue }
    }

    var isDuoFolded: Bool {
        get { self[DuoFoldedKey.self] }
        set { self[DuoFoldedKey.self] = newValue }
    }
}

/// 기기 이름을 하드코딩하지 않고 시스템이 제공하는 힌지 지원 여부와 접힘 상태를 확인한다.
/// 실제 배치는 이 값과 별도로 현재 창의 크기/크기 클래스로 결정한다.
struct DuoDisplaySupport: ViewModifier {
    @State private var hasHinge = false
    @State private var isFolded = false

    func body(content: Content) -> some View {
        content
            .environment(\.isDuoDevice, hasHinge)
            .environment(\.isDuoFolded, isFolded)
            .background {
                if #available(iOS 27.1, *), AppLayout.isPhone {
                    HingeAvailabilityObserver { folded in
                        hasHinge = true
                        isFolded = folded
                    }
                        .frame(width: 0, height: 0)
                }
            }
    }
}

@available(iOS 27.1, *)
private struct HingeAvailabilityObserver: UIViewRepresentable {
    let onAvailable: (Bool) -> Void
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.addInteraction(UIHingeInteraction { _, update in
            guard let hinge = update.hinge else { return }
            let isFolded = hinge.status == .closed
            DispatchQueue.main.async { onAvailable(isFolded) }
        })
        return view
    }
    func updateUIView(_ view: UIView, context: Context) {}
}
