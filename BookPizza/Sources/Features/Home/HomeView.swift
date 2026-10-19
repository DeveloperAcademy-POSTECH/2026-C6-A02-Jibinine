//
//  HomeView.swift
//  BookPizza
//
//  Created by kosoobin on 10/6/26.
//

import SwiftUI

/// 홈 탭. 다른 담당 화면으로의 이동은 호출하는 쪽에서 연결한다.
struct HomeView: View {
    private let onCreateRoom: () -> Void
    private let onJoinWithCode: () -> Void

    // TODO: 홈의 화면 연결 단계에서 방 만들기·초대코드 참여 동작을 주입한다.
    init(
        onCreateRoom: @escaping () -> Void = {},
        onJoinWithCode: @escaping () -> Void = {}
    ) {
        self.onCreateRoom = onCreateRoom
        self.onJoinWithCode = onJoinWithCode
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    Text("홈")
                        .font(Font.Pretendard.display)
                        .tracking(-0.56)
                        .foregroundStyle(Color.textPrimary)

                    // 빈 상태는 가로에서만 알림을 오른쪽에 두고, 세로에서는 아래에 둔다.
                    HomeEmptyStateView(
                        usesLandscapeLayout: geometry.size.width > geometry.size.height,
                        onCreateRoom: onCreateRoom,
                        onJoinWithCode: onJoinWithCode
                    )
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 32)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
        .background(Color.surfaceCanvas.ignoresSafeArea())
        .navigationTitle("홈")
        .toolbar(.hidden, for: .navigationBar)
    }
}

private struct HomePreview: View {
    init() {
        RoomPreviewFonts.registerIfNeeded()
    }

    var body: some View {
        NavigationStack {
            HomeView()
        }
        .preferredColorScheme(.light)
    }
}

#Preview("홈 · 빈 상태 · 세로", traits: .portrait) {
    HomePreview()
}

#Preview("홈 · 빈 상태 · 가로", traits: .landscapeRight) {
    HomePreview()
}
