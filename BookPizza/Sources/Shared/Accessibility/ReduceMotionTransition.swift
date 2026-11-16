//
//  ReduceMotionTransition.swift
//  BookPizza
//
//  Created by JISEOK SONG on 11/15/26.
//

import SwiftUI

extension View {
    /// 동작 줄이기가 켜지면 삽입·제거 효과를 위치 변화 없는 페이드로 바꾼다.
    /// 애니메이션은 조건부 콘텐츠를 감싸는 상위 뷰에 적용해야 사라질 때도 재생된다.
    func reduceMotionTransition(_ transition: AnyTransition) -> some View {
        modifier(ReduceMotionTransitionModifier(transition: transition))
    }
}

private struct ReduceMotionTransitionModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let transition: AnyTransition

    func body(content: Content) -> some View {
        content.transition(reduceMotion ? .opacity : transition)
    }
}
