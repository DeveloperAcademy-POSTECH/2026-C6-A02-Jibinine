//
//  GuestRoomView.swift
//  BookPizza
//

import SwiftUI

/// 로그인 전 교환독서 탭입니다. 방 데이터는 조회하지 않고 로그인 진입만 제공합니다.
struct GuestRoomView: View {
    @Environment(\.requestAuthentication) private var requestAuthentication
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

                    VStack(spacing: Layout.loginButtonSpacing) {
                        VStack(spacing: Layout.messageSpacing) {
                            Image("firepot-key")
                                .resizable()
                                .scaledToFit()
                                .frame(width: Layout.imageWidth, height: Layout.imageHeight)

                            Text("로그인이 필요한 페이지입니다.")
                                .font(Font.Pretendard.body)
                                .foregroundStyle(Color.textSecondary)
                                .accessibilityLabel(voiceOver("room.list.guest.loginRequired", "로그인이 필요한 페이지입니다."))
                        }

                        Button("로그인하기") {
                            requestAuthentication()
                        }
                        .buttonStyle(.primary)
                        .frame(width: Layout.loginButtonWidth)
                        .accessibilityLabel(voiceOver("room.list.guest.logIn", "로그인하기"))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(
                        Color.surfaceCard,
                        in: RoundedRectangle(cornerRadius: Layout.cardCornerRadius)
                    )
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
        static let cardCornerRadius: CGFloat = 16
        static let messageSpacing: CGFloat = 20
        static let loginButtonSpacing: CGFloat = 32
        static let imageWidth: CGFloat = 109
        static let imageHeight: CGFloat = 88
        static let loginButtonWidth: CGFloat = 140
    }
}

#Preview("Guest Room") {
    NavigationStack {
        GuestRoomView()
    }
}
