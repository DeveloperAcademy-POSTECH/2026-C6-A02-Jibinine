//
//  ReadingTextKeyboardAvoidance.swift
//  BookPizza
//
//  Created by JISEOK SONG on 11/4/26.
//

import UIKit

/// 텍스트 입력의 표시 위치는 뷰 계층에서 처리하고, 메모 저장 모델과 분리한다.
@MainActor
protocol ReadingTextInputVisibilityHandling: AnyObject {
    func prepareTextInput(_ editor: UITextView)
    func cancelTextInputPreparation(_ editor: UITextView)
    func revealTextInput(_ editor: UITextView)
    func endTextInput(_ editor: UITextView)
}

/// 고정된 책 캔버스에 키보드 회피용 스크롤 여백만 일시적으로 추가한다.
@MainActor
final class ReadingTextKeyboardAvoidance: NSObject {
    private weak var viewport: UIView?
    private weak var scrollView: UIScrollView?
    private weak var editor: UITextView?
    private weak var pendingEditor: UITextView?
    private weak var keyboardScreen: UIScreen?
    private var keyboardFrame: CGRect?
    private var hasObservedKeyboard = false
    private var isWaitingForKeyboardTransition = false
    private var originalPosition: (inset: UIEdgeInsets, offset: CGPoint)?
    private var isActive = true
    private var isChangingLayout = false
    private let onAvoidanceChange: () -> Void
    private(set) var isAvoidingKeyboard = false

    init(viewport: UIView, scrollView: UIScrollView, onAvoidanceChange: @escaping () -> Void) {
        self.viewport = viewport
        self.scrollView = scrollView
        self.onAvoidanceChange = onAvoidanceChange
        super.init()
        viewport.keyboardLayoutGuide.followsUndockedKeyboard = true
        viewport.keyboardLayoutGuide.usesBottomSafeArea = false
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardChanged(_:)),
                                             name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardHidden(_:)),
                                             name: UIResponder.keyboardWillHideNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardDidHide(_:)),
                                             name: UIResponder.keyboardDidHideNotification, object: nil)
    }

    func prepare(_ editor: UITextView) {
        guard isActive, let scrollView, editor.window != nil,
              editor.isDescendant(of: scrollView) else { return }
        pendingEditor = editor
    }

    func cancelPreparation(_ editor: UITextView) {
        guard pendingEditor === editor else { return }
        pendingEditor = nil
        isWaitingForKeyboardTransition = false
        restoreIfInputEnded()
    }

    func reveal(_ editor: UITextView) {
        guard isActive, let viewport, let scrollView, let window = viewport.window,
              editor.window === window, editor.isFirstResponder, editor.isDescendant(of: scrollView) else { return }
        self.editor = editor
        if pendingEditor === editor { pendingEditor = nil }
        guard !isChangingLayout else { return }
        // 커서가 움직일 때마다 저장하면 이미 올린 위치가 원래 위치로 누적되므로 한 번만 기억한다.
        if originalPosition == nil {
            originalPosition = (scrollView.contentInset, scrollView.contentOffset)
        }
        update(duration: 0.2, options: [.beginFromCurrentState, .allowUserInteraction])
    }

    func end(_ editor: UITextView) {
        guard self.editor === editor else { return }
        self.editor = nil
        restoreIfInputEnded()
    }

    private func restoreIfInputEnded() {
        // 선택 상태 반영과 포커스 재시도 동안에는 다음 메모의 예약이 복귀를 막는다.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.editor == nil, self.pendingEditor == nil, !self.isChangingLayout else { return }
            self.restore(duration: 0.2, options: [.beginFromCurrentState, .allowUserInteraction])
        }
    }

    /// 새 창 크기의 기본 배율을 계산하는 동안 중간 geometry로 회피하지 않는다.
    func beginLayoutChange() {
        isChangingLayout = true
        restore(duration: 0, options: [])
    }

    func endLayoutChange() {
        isChangingLayout = false
        // 회전 전의 확대 위치 대신 새 창 크기에서 돌아올 위치를 다시 기억한다.
        if editor?.isFirstResponder == true, let scrollView {
            originalPosition = (scrollView.contentInset, scrollView.contentOffset)
        }
        update(duration: 0, options: [])
    }

    func refreshLayout() {
        update(duration: 0, options: [])
    }

    /// 쪽 이동·화면 종료는 입력 예약과 임시 위치를 모두 정리한다.
    func reset() {
        editor = nil
        pendingEditor = nil
        isWaitingForKeyboardTransition = false
        isChangingLayout = false
        restore(duration: 0, options: [])
    }

    func stop() {
        isActive = false
        NotificationCenter.default.removeObserver(self)
        reset()
        keyboardFrame = nil
        keyboardScreen = nil
    }

    @objc private func keyboardChanged(_ notification: Notification) {
        guard isActive, let viewport, let window = viewport.window,
              let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
        let screen = notification.object as? UIScreen ?? window.windowScene?.screen
        guard let screen, screen === window.windowScene?.screen else { return }
        hasObservedKeyboard = true
        isWaitingForKeyboardTransition = false
        keyboardScreen = screen
        keyboardFrame = frame
        let animation = animation(for: notification)
        update(duration: animation.duration, options: animation.options)
    }

    @objc private func keyboardHidden(_ notification: Notification) {
        if let screen = notification.object as? UIScreen, let keyboardScreen, screen !== keyboardScreen { return }
        hasObservedKeyboard = true
        keyboardFrame = nil
        keyboardScreen = nil
        // 숨김 상태는 기록하되 다음 메모의 포커스 전환 동안 화면 복귀만 보류한다.
        if pendingEditor != nil {
            isWaitingForKeyboardTransition = true
            return
        }
        let animation = animation(for: notification)
        restore(duration: animation.duration, options: animation.options)
    }

    @objc private func keyboardDidHide(_ notification: Notification) {
        guard keyboardFrame == nil else { return }
        isWaitingForKeyboardTransition = false
        guard pendingEditor == nil else { return }
        restore(duration: 0, options: [])
    }

    private func update(duration: TimeInterval, options: UIView.AnimationOptions) {
        guard isActive, !isChangingLayout, !isWaitingForKeyboardTransition,
              let viewport, let scrollView, let editor, let window = viewport.window,
              editor.isFirstResponder, editor.window === window,
              pendingEditor == nil || pendingEditor === editor else { return }
        // 키보드 알림의 화면 좌표를 리더 좌표로 변환해 창 위치와 페이지 배율을 함께 반영한다.
        let keyboard: CGRect
        if let keyboardScreen, let keyboardFrame {
            keyboard = keyboardScreen.coordinateSpace.convert(keyboardFrame, to: viewport)
        } else if !hasObservedKeyboard {
            // 가로·세로 전환으로 새 리더가 생기면 이미 열린 키보드의 알림을 놓칠 수 있다.
            keyboard = viewport.keyboardLayoutGuide.layoutFrame
        } else {
            keyboard = .null
        }
        let viewportFrame = scrollView.convert(scrollView.bounds, to: viewport)
        if originalPosition == nil {
            originalPosition = (scrollView.contentInset, scrollView.contentOffset)
        }
        guard let originalPosition else { return }

        // 입력창을 감싼 메모 상자까지 변환해야 페이지 배율에 따라 커지는 여백도 포함된다.
        let inputContainer = editor.superview ?? editor
        let inputRect = inputContainer.convert(inputContainer.bounds, to: scrollView)
        let caret = editor.selectedTextRange.map { editor.caretRect(for: $0.end) }
            ?? CGRect(x: 0, y: 0, width: 2, height: editor.font?.lineHeight ?? 24)
        let caretRect = editor.convert(caret, to: scrollView)
        let adjustment = ReadingTextKeyboardLayout.adjustment(
            inputRect: inputRect, caretRect: caretRect,
            keyboardRect: keyboard.offsetBy(dx: -viewportFrame.minX, dy: -viewportFrame.minY),
            viewport: scrollView.bounds.size, originalOffset: originalPosition.offset,
            contentHeight: scrollView.contentSize.height,
            topInset: originalPosition.inset.top, bottomInset: originalPosition.inset.bottom
        )
        var inset = originalPosition.inset
        inset.top = adjustment.topInset
        inset.bottom = adjustment.bottomInset
        let offset = CGPoint(x: originalPosition.offset.x, y: adjustment.offsetY)
        setAvoiding(inset != originalPosition.inset || offset != originalPosition.offset)
        apply(inset: inset, offset: offset, duration: duration, options: options)
    }

    private func restore(duration: TimeInterval, options: UIView.AnimationOptions) {
        guard let originalPosition else { return }
        self.originalPosition = nil
        setAvoiding(false)
        apply(inset: originalPosition.inset, offset: originalPosition.offset, duration: duration, options: options)
    }

    private func setAvoiding(_ avoiding: Bool) {
        guard isAvoidingKeyboard != avoiding else { return }
        isAvoidingKeyboard = avoiding
        onAvoidanceChange()
    }

    private func apply(inset: UIEdgeInsets, offset: CGPoint, duration: TimeInterval, options: UIView.AnimationOptions) {
        guard let scrollView, scrollView.contentInset != inset
                || abs(scrollView.contentOffset.y - offset.y) > 0.5
                || abs(scrollView.contentOffset.x - offset.x) > 0.5 else { return }
        let changes = {
            scrollView.contentInset = inset
            scrollView.setContentOffset(offset, animated: false)
        }
        if UIAccessibility.isReduceMotionEnabled {
            // UIKit에서는 현재 시스템 설정을 읽고, 키보드의 바깥 애니메이션도 상속하지 않는다.
            UIView.performWithoutAnimation(changes)
        } else if duration > 0, scrollView.window != nil {
            UIView.animate(withDuration: duration, delay: 0, options: options, animations: changes)
        } else {
            changes()
        }
    }

    private func animation(for notification: Notification) -> (duration: TimeInterval, options: UIView.AnimationOptions) {
        let duration = notification.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double ?? 0.25
        let curve = notification.userInfo?[UIResponder.keyboardAnimationCurveUserInfoKey] as? UInt ?? 0
        return (duration, UIView.AnimationOptions(rawValue: curve << 16).union([.beginFromCurrentState, .allowUserInteraction]))
    }
}
