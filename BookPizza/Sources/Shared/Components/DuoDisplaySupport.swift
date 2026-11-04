import SwiftUI
import UIKit

private struct DuoDeviceKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var isDuoDevice: Bool {
        get { self[DuoDeviceKey.self] }
        set { self[DuoDeviceKey.self] = newValue }
    }
}

/// 기기 이름을 하드코딩하지 않고 시스템이 제공하는 힌지 지원 여부를 확인한다.
/// 실제 배치는 이 값과 별도로 현재 창의 크기/크기 클래스로 결정한다.
struct DuoDisplaySupport: ViewModifier {
    @State private var hasHinge = false

    func body(content: Content) -> some View {
        content
            .environment(\.isDuoDevice, hasHinge)
            .background {
                if #available(iOS 27.1, *), AppLayout.isPhone {
                    HingeAvailabilityObserver { hasHinge = true }
                        .frame(width: 0, height: 0)
                }
            }
    }
}

@available(iOS 27.1, *)
private struct HingeAvailabilityObserver: UIViewRepresentable {
    let onAvailable: () -> Void
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.addInteraction(UIHingeInteraction { _, update in
            guard update.hinge != nil else { return }
            DispatchQueue.main.async { onAvailable() }
        })
        return view
    }
    func updateUIView(_ view: UIView, context: Context) {}
}
