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
    func revealTextInput(_ editor: UITextView)
    func endTextInput(_ editor: UITextView)
}

/// 고정된 책 캔버스에 키보드 회피용 스크롤 여백만 일시적으로 추가한다.
@MainActor
final class ReadingTextKeyboardAvoidance: NSObject {
    private weak var viewport: UIView?
    private weak var scrollView: UIScrollView?
    private weak var editor: UITextView?
    private weak var keyboardScreen: UIScreen?
    private var keyboardFrame: CGRect?
    private var originalPosition: (inset: UIEdgeInsets, offset: CGPoint)?
    private var isActive = true
    private let onAvoidanceChange: () -> Void
    private(set) var isAvoidingKeyboard = false

    init(viewport: UIView, scrollView: UIScrollView, onAvoidanceChange: @escaping () -> Void) {
        self.viewport = viewport
        self.scrollView = scrollView
        self.onAvoidanceChange = onAvoidanceChange
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardChanged(_:)),
                                             name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardHidden(_:)),
                                             name: UIResponder.keyboardWillHideNotification, object: nil)
    }

    func reveal(_ editor: UITextView) {
        guard isActive, let viewport, let scrollView, let window = viewport.window,
              editor.window === window, editor.isFirstResponder, editor.isDescendant(of: scrollView) else { return }
        self.editor = editor
        // 커서가 움직일 때마다 저장하면 이미 올린 위치가 원래 위치로 누적되므로 한 번만 기억한다.
        if originalPosition == nil {
            originalPosition = (scrollView.contentInset, scrollView.contentOffset)
        }
        update(duration: 0.2, options: [.beginFromCurrentState, .allowUserInteraction])
    }

    func end(_ editor: UITextView) {
        guard self.editor === editor else { return }
        self.editor = nil
        // 복귀 전에 새 입력이 시작됐으면 그 입력의 화면 위치를 유지한다.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.editor == nil else { return }
            self.restore(duration: 0.2, options: [.beginFromCurrentState, .allowUserInteraction])
        }
    }

    /// 쪽 이동·리더 크기 변경은 기존 확대 해제 동작에 맞춰 임시 위치부터 정리한다.
    func reset() {
        editor = nil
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
        keyboardScreen = screen
        keyboardFrame = frame
        let animation = animation(for: notification)
        update(duration: animation.duration, options: animation.options)
    }

    @objc private func keyboardHidden(_ notification: Notification) {
        if let screen = notification.object as? UIScreen, let keyboardScreen, screen !== keyboardScreen { return }
        keyboardFrame = nil
        keyboardScreen = nil
        let animation = animation(for: notification)
        restore(duration: animation.duration, options: animation.options)
    }

    private func update(duration: TimeInterval, options: UIView.AnimationOptions) {
        guard let viewport, let scrollView, let editor, let window = viewport.window,
              editor.isFirstResponder, editor.window === window,
              let keyboardScreen, let keyboardFrame else { return }
        // 키보드 알림의 화면 좌표를 리더 좌표로 변환해 창 위치와 페이지 배율을 함께 반영한다.
        let keyboard = keyboardScreen.coordinateSpace.convert(keyboardFrame, to: viewport)
        let viewportFrame = scrollView.convert(scrollView.bounds, to: viewport)
        let overlap = viewportFrame.intersection(keyboard)
        // 우선 일반 도킹 키보드에 대응한다. 떠 있는 키보드는 별도 겹침 정책으로 보완한다.
        guard !overlap.isNull, overlap.height > 0,
              keyboard.maxY >= viewportFrame.maxY - 1,
              overlap.width >= viewportFrame.width - 1 else {
            restore(duration: duration, options: options)
            return
        }

        if originalPosition == nil {
            originalPosition = (scrollView.contentInset, scrollView.contentOffset)
        }
        guard let originalPosition else { return }

        var inset = originalPosition.inset
        inset.bottom += viewportFrame.maxY - overlap.minY + ReadingTextKeyboardLayout.margin
        // 입력창을 감싼 메모 상자까지 변환해야 페이지 배율에 따라 커지는 여백도 포함된다.
        let inputContainer = editor.superview ?? editor
        let inputRect = inputContainer.convert(inputContainer.bounds, to: scrollView)
        let caret = editor.selectedTextRange.map { editor.caretRect(for: $0.end) }
            ?? CGRect(x: 0, y: 0, width: 2, height: editor.font?.lineHeight ?? 24)
        let caretRect = editor.convert(caret, to: scrollView)
        let offset = CGPoint(x: originalPosition.offset.x, y: ReadingTextKeyboardLayout.offsetY(
            inputRect: inputRect, caretRect: caretRect, visibleHeight: overlap.minY - viewportFrame.minY,
            originalOffsetY: originalPosition.offset.y, contentHeight: scrollView.contentSize.height,
            viewportHeight: scrollView.bounds.height, topInset: inset.top, bottomInset: inset.bottom
        ))
        setAvoiding(true)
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
        if duration > 0, scrollView.window != nil {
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
