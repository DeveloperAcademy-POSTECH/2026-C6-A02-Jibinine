//
//  DoughLoadingIndicator.swift
//  BookPizza
//
//  Created by JISEOK SONG on 11/13/26.
//

import SwiftUI

/// 로딩 문구와 레이아웃은 호출 화면이 유지하고, 로딩 그림만 공통으로 제공한다.
struct DoughLoadingIndicator: View {
    enum Size: CGFloat {
        case small = 24
        case medium = 48
        case large = 112
    }

    var size: Size = .medium
    var isPlaying = true
    /// 그림만 있는 로딩에서 기존 안내를 전달한다. 문구나 버튼이 안내하는 경우에는 생략한다.
    var spokenLabel: String? = nil

    var body: some View {
        DoughSpinView(isPlaying: isPlaying, repeatCount: nil)
            .frame(width: size.rawValue, height: size.rawValue)
            .allowsHitTesting(false)
            // 도우 자체의 일러스트 설명 대신 각 화면의 기존 로딩 안내만 읽는다.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenLabel ?? "")
            .accessibilityHidden(spokenLabel == nil)
    }
}

#Preview("공통 도우 로딩") {
    @Previewable @State var showsLoading = true
    @Previewable @State var isPlaying = true

    VStack(spacing: 24) {
        Toggle("로딩 표시", isOn: $showsLoading)
        Toggle("재생", isOn: $isPlaying)

        if showsLoading {
            DoughLoadingIndicator(size: .large, isPlaying: isPlaying)
            Text("기존 로딩 문구")
            HStack(spacing: 24) {
                DoughLoadingIndicator(size: .medium, isPlaying: isPlaying)
                DoughLoadingIndicator(size: .small, isPlaying: isPlaying)
            }
            Button {} label: {
                HStack(spacing: 8) {
                    DoughLoadingIndicator(size: .small, isPlaying: isPlaying)
                    Text("저장 중")
                }
            }
            .buttonStyle(.primary)
            .frame(width: 112)
            .disabled(true)
        }

        Divider()
        Text("방 상세 일러스트 · 기존 5회 재생")
            .font(.caption)
        DoughSpinView()
            .frame(width: 112, height: 112)
    }
    .padding(24)
}
