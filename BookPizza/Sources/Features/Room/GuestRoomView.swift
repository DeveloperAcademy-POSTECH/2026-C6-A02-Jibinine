//
//  GuestRoomView.swift
//  BookPizza
//

import SwiftUI

/// 로그인 전 교환독서 탭입니다. 방 데이터는 조회하지 않고 로그인 진입만 제공합니다.
struct GuestRoomView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @State private var isAddMenuPresented = false
    @State private var showsAuthenticationAlert = false

    var body: some View {
        AppLayoutReader { layout in
            ZStack {
                roomContent(layout: layout)
                    .phoneTabHeader("교환독서", accessibilityTitle: voiceOver("room.list.phoneTitle", "RETO, 교환독서"))
                    .allowsHitTesting(!isAddMenuPresented)
                    .accessibilityHidden(isAddMenuPresented)

                RoomListAddMenuView(
                    isPresented: $isAddMenuPresented,
                    onCreateRoom: showAuthenticationAlert,
                    onJoinWithCode: showAuthenticationAlert
                )
            }
        }
        .background(Color.surfaceCanvas.ignoresSafeArea())
        .navigationTitle("교환독서")
        .toolbar(.hidden, for: .navigationBar)
        .authenticationRequiredAlert(isPresented: $showsAuthenticationAlert)
        .onDisappear { isAddMenuPresented = false }
    }
}

private extension GuestRoomView {
    func roomContent(layout: AppWindowLayout) -> some View {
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
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: RoomListAddMenuView.reservedBottomSpace(for: layout))
        }
    }

    func showAuthenticationAlert() {
        showsAuthenticationAlert = true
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
