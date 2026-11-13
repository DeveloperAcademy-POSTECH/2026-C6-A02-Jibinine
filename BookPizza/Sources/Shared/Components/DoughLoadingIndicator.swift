//
//  DoughLoadingIndicator.swift
//  BookPizza
//
//  Created by JISEOK SONG on 11/13/26.
//

import SwiftUI

/// 화면에 보이는 로딩 문구와 함께 사용한다. 문구와 레이아웃은 호출 화면이 유지한다.
struct DoughLoadingIndicator: View {
    enum Size: CGFloat {
        case small = 24
        case medium = 48
        case large = 112
    }

    var size: Size = .medium
    var isPlaying = true

    var body: some View {
        DoughSpinView(isPlaying: isPlaying, repeatCount: nil)
            .frame(width: size.rawValue, height: size.rawValue)
            .allowsHitTesting(false)
            // 함께 표시하는 문구나 버튼이 로딩 상태를 안내한다.
            .accessibilityHidden(true)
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
