//
//  GuestRoomView.swift
//  BookPizza
//

import SwiftUI

/// 로그인 전 교환독서 탭입니다. 방 데이터는 조회하지 않고 로그인 진입만 제공합니다.
/// - 방 만들기·참여 플로팅 버튼(+)은 로그인한 경우에만 보여서 여기에는 없다
struct GuestRoomView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver

    var body: some View {
        roomContent
            .phoneTabHeader("교환독서", accessibilityTitle: voiceOver("room.list.phoneTitle", "RETO, 교환독서"))
            .background(Color.surfaceCanvas.ignoresSafeArea())
            .navigationTitle("교환독서")
            .toolbar(.hidden, for: .navigationBar)
    }
}

private extension GuestRoomView {
    var roomContent: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: Layout.titleSpacing) {
                    TabScreenTitle("교환독서", accessibilityTitle: voiceOver("tab.exchange", "교환독서"))

                    LoginRequiredCard()
                }
                .tabScreenPadding()
                .frame(minHeight: geometry.size.height, alignment: .topLeading)
                .frame(width: geometry.size.width, alignment: .topLeading)
            }
        }
    }

    enum Layout {
        static let titleSpacing: CGFloat = 32
    }
}

#Preview("Guest Room") {
    NavigationStack {
        GuestRoomView()
    }
}
