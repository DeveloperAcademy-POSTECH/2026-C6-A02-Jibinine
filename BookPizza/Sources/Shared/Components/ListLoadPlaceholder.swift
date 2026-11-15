//
//  ListLoadPlaceholder.swift
//  BookPizza
//
//  Created by JISEOK SONG on 11/3/26.
//

import SwiftUI

/// 제목·검색 영역·탭은 남겨 두고, 아직 데이터가 없는 본문 영역에만 표시한다.
struct ListLoadPlaceholder: View {
    @Environment(\.voiceOverLocalization) private var voiceOver

    let phase: ListLoadState.Phase
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            if phase == .failed {
                Text("방 목록을 불러오지 못했어요.")
                    .font(Font.Pretendard.headline)
                    .foregroundStyle(Color.textPrimary)
                    .accessibilityLabel(voiceOver("room.list.loading.failed", "방 목록을 불러오지 못했어요."))
                Text("네트워크 연결을 확인한 후 다시 시도해 주세요.")
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textSecondary)
                    .accessibilityLabel(voiceOver("room.list.loading.retryHint", "네트워크 연결을 확인한 후 다시 시도해 주세요."))
                Button("다시 시도", action: onRetry)
                    .buttonStyle(.primary)
                    .frame(maxWidth: 220)
                    .accessibilityLabel(voiceOver("room.list.loading.retry", "다시 시도"))
            } else {
                DoughLoadingIndicator(size: .large)
                Text("교환독서 정보를 불러오는 중이에요.")
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textSecondary)
                    .accessibilityLabel(voiceOver("room.list.loading.inProgress", "교환독서 정보를 불러오는 중이에요."))
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, minHeight: 220)
    }
}

#Preview("목록 로딩") {
    ListLoadPlaceholder(phase: .loading, onRetry: {})
        .padding(32)
        .background(Color.surfaceCanvas)
}
