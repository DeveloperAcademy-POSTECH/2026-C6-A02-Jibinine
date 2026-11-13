//
//  DoughLoadingIndicatorView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 11/13/26.
//

import SwiftUI
import UIKit

/// UIKit의 페이지·메모에서도 공통 도우를 사용한다. 로딩이 끝나면 SwiftUI 타임라인도 제거한다.
@MainActor
final class DoughLoadingIndicatorView: UIView {
    private let size: DoughLoadingIndicator.Size
    private var content: UIView?
    private var isAnimating = false
    private var isApplicationActive = UIApplication.shared.applicationState == .active
    private var lifecycleObservers: [NSObjectProtocol] = []

    init(size: DoughLoadingIndicator.Size = .medium) {
        self.size = size
        super.init(frame: CGRect(origin: .zero, size: CGSize(width: size.rawValue, height: size.rawValue)))
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        isHidden = true
        for name in [UIApplication.willResignActiveNotification, UIApplication.didBecomeActiveNotification] {
            lifecycleObservers.append(NotificationCenter.default.addObserver(
                forName: name, object: nil, queue: .main
            ) { [weak self] notification in
                MainActor.assumeIsolated {
                    self?.isApplicationActive = notification.name == UIApplication.didBecomeActiveNotification
                    self?.updateContent()
                }
            })
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        for observer in lifecycleObservers { NotificationCenter.default.removeObserver(observer) }
    }

    func startAnimating() {
        isAnimating = true
        isHidden = false
        updateContent()
    }

    func stopAnimating() {
        isAnimating = false
        isHidden = true
        updateContent()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateContent()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        content?.frame = bounds
    }

    private func updateContent() {
        guard isAnimating, window != nil, isApplicationActive else {
            content?.removeFromSuperview()
            content = nil
            return
        }
        guard content == nil else { return }
        let configuration = UIHostingConfiguration {
            DoughLoadingIndicator(size: size)
                // UIKit 호스트의 Scene 환경에 의존하지 않고 위 앱 알림으로 재생 기간을 관리한다.
                .environment(\.scenePhase, .active)
        }.margins(.all, 0)
        let hostedView = configuration.makeContentView()
        hostedView.backgroundColor = .clear
        hostedView.isUserInteractionEnabled = false
        hostedView.frame = bounds
        addSubview(hostedView)
        content = hostedView
    }
}
