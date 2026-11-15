//
//  CappedScaledMetric.swift
//  BookPizza
//
//  Created by kosoobin on 11/16/26.
//

import SwiftUI

/// 글자 크기(더 큰 텍스트)를 따라 커지되, 최대 배율까지만 커지는 크기 값
/// - @ScaledMetric은 본문 비율을 그대로 따라가서 AX5에서는 3배 가까이 커진다 → 아이콘·원형 버튼이 너무 커짐
/// - 기본 글자 크기에서는 기본값 그대로, 글자를 키우면 같이 커지다가 기본값 × maxScale에서 멈춘다
/// - 사용:
///   @CappedScaledMetric private var iconSize: CGFloat = 24            // 24 → 최대 36 (1.5배)
///   @CappedScaledMetric(maxScale: 2) private var iconSize: CGFloat = 20
///   @CappedScaledMetric private var iconScale: CGFloat = 1             // 배율로 받아 크기마다 곱해 쓰기
@propertyWrapper
struct CappedScaledMetric: DynamicProperty {
    @ScaledMetric private var scaledValue: CGFloat
    private let maximumValue: CGFloat

    init(wrappedValue: CGFloat, relativeTo textStyle: Font.TextStyle = .body, maxScale: CGFloat = 1.5) {
        _scaledValue = ScaledMetric(wrappedValue: wrappedValue, relativeTo: textStyle)
        maximumValue = wrappedValue * maxScale
    }

    var wrappedValue: CGFloat {
        min(scaledValue, maximumValue)
    }
}
