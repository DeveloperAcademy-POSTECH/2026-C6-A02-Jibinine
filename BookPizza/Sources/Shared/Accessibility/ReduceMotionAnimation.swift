//
//  ReduceMotionAnimation.swift
//  BookPizza
//
//  Created by JISEOK SONG on 11/15/26.
//

import SwiftUI

extension View {
    /// 동작 줄이기가 켜지면 기본적으로 애니메이션 없이 상태를 반영한다.
    /// 불투명도처럼 움직임이 없는 변화에만 reducedAnimation으로 대체 효과를 지정한다.
    func reduceMotionAnimation<Value: Equatable>(
        _ animation: Animation?,
        reducedAnimation: Animation? = nil,
        value: Value
    ) -> some View {
        modifier(ReduceMotionAnimationModifier(
            animation: animation,
            reducedAnimation: reducedAnimation,
            value: value
        ))
    }
}

private struct ReduceMotionAnimationModifier<Value: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let animation: Animation?
    let reducedAnimation: Animation?
    let value: Value

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? reducedAnimation : animation, value: value)
    }
}
