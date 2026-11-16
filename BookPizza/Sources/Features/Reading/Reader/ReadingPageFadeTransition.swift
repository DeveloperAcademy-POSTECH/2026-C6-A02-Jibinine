//
//  ReadingPageFadeTransition.swift
//  BookPizza
//
//  Created by JISEOK SONG on 11/15/26.
//

import UIKit

/// 다음 본문을 준비하는 동안 이전 페이지를 유지하고, 준비 후 위치 변화 없이 겹쳐 전환한다.
@MainActor
final class ReadingPageFadeTransition {
    private weak var container: UIView?
    private var snapshot: UIView?
    private var animator: UIViewPropertyAnimator?
    private var isReady: (() -> Bool)?
    private var completion: (() -> Void)?
    private var timeoutTask: Task<Void, Never>?
    private var backgroundObserver: NSObjectProtocol?

    var isActive: Bool { snapshot != nil }

    /// 반환한 뷰의 identity로 취소된 이전 페이지의 늦은 콜백을 구분한다.
    func begin(in container: UIView) -> UIView? {
        cancel()
        guard container.window != nil, UIApplication.shared.applicationState == .active,
              let snapshot = container.snapshotView(afterScreenUpdates: false) else { return nil }
        self.container = container
        self.snapshot = snapshot
        snapshot.frame = container.bounds
        snapshot.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        // 이전 모습 아래의 새 메모가 보이지 않는 상태에서 편집되지 않게 입력을 막는다.
        snapshot.isUserInteractionEnabled = true
        snapshot.accessibilityElementsHidden = true
        snapshot.isAccessibilityElement = false
        container.addSubview(snapshot)
        return snapshot
    }

    /// 타깃이 실제 뷰 계층에 붙은 후 호출한다. HTML은 화면에 나타날 때 준비를 시작한다.
    func revealWhenReady(_ snapshot: UIView, isReady: @escaping () -> Bool,
                         completion: @escaping () -> Void) {
        guard self.snapshot === snapshot else { return }
        self.isReady = isReady
        self.completion = completion
        backgroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.finish() }
        }
        refresh()
        guard self.snapshot === snapshot, animator == nil else { return }
        // WebKit 준비가 지연되어도 이전 화면이 조작을 계속 가리지 않도록 상한을 둔다.
        timeoutTask = Task { @MainActor [weak self, weak snapshot] in
            do { try await Task.sleep(for: .seconds(2)) }
            catch { return }
            guard let self, let snapshot, self.snapshot === snapshot else { return }
            self.fadeOut()
        }
    }

    func refresh() {
        guard let container, let snapshot else { return }
        container.bringSubviewToFront(snapshot)
        guard let isReady else { return }
        guard container.window != nil, UIApplication.shared.applicationState == .active else { finish(); return }
        guard isReady() else { return }
        fadeOut()
    }

    func cancel() {
        completion = nil
        finish()
    }

    private func fadeOut() {
        guard animator == nil, let snapshot else { return }
        timeoutTask?.cancel()
        timeoutTask = nil
        let animator = UIViewPropertyAnimator(duration: 0.18, curve: .easeInOut) {
            snapshot.alpha = 0
        }
        animator.addCompletion { [weak self, weak snapshot] _ in
            guard let self, let snapshot, self.snapshot === snapshot else { return }
            self.finish()
        }
        self.animator = animator
        animator.startAnimation()
    }

    private func finish() {
        let completion = completion
        self.completion = nil
        isReady = nil
        let snapshot = snapshot
        self.snapshot = nil
        container = nil
        timeoutTask?.cancel()
        timeoutTask = nil
        if let backgroundObserver { NotificationCenter.default.removeObserver(backgroundObserver) }
        backgroundObserver = nil
        let animator = animator
        self.animator = nil
        if animator?.state == .active { animator?.stopAnimation(true) }
        snapshot?.removeFromSuperview()
        completion?()
    }
}
