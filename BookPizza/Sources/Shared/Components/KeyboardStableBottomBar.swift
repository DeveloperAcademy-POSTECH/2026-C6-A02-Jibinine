//
//  KeyboardStableBottomBar.swift
//  BookPizza
//

import SwiftUI
import UIKit

extension View {
    /// 화면 하단에 고정한 버튼 영역. 텍스트 입력 중 키보드가 올라와도 버튼이 키보드 위로 따라 올라오지 않는다.
    /// - 키보드가 화면 하단을 가리는 동안에는 버튼을 숨기고, 스크롤 영역의 키보드 회피는 그대로 둬서 입력칸이 가려지지 않게 한다.
    func keyboardStableBottomBar<Bar: View>(
        spacing: CGFloat? = nil,
        @ViewBuilder _ bar: @escaping () -> Bar
    ) -> some View {
        modifier(KeyboardStableBottomBarModifier(spacing: spacing, bar: bar))
    }
}

private struct KeyboardStableBottomBarModifier<Bar: View>: ViewModifier {
    let spacing: CGFloat?
    let bar: () -> Bar

    @State private var isKeyboardCoveringBottom = false

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: spacing) {
                if !isKeyboardCoveringBottom {
                    bar()
                }
            }
            .onReceive(
                NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)
            ) { notification in
                isKeyboardCoveringBottom = Self.coversBottom(notification)
            }
            .onReceive(
                NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)
            ) { _ in
                isKeyboardCoveringBottom = false
            }
    }

    /// 하드웨어 키보드의 단축키 막대나 iPad의 떠 있는 키보드처럼 하단을 가리지 않는 경우는 제외한다.
    private static func coversBottom(_ notification: Notification) -> Bool {
        guard let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
              frame.height > minimumKeyboardHeight
        else {
            return false
        }

        guard let screen = notification.object as? UIScreen else { return true }
        return frame.maxY >= screen.bounds.maxY - 1 && frame.minY < screen.bounds.maxY
    }

    private static var minimumKeyboardHeight: CGFloat { 100 }
}
