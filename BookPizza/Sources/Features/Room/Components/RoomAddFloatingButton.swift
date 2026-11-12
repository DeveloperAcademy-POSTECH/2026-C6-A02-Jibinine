//
//  RoomAddFloatingButton.swift
//  BookPizza
//
//  Created by kosoobin on 11/12/26.
//

import SwiftUI

/// 방 만들기·참여 플로팅 버튼(+)을 화면에 붙이는 modifier
/// - 교환독서 탭의 + 버튼과 같은 RoomListAddMenuView를 써서 모양·위치·메뉴가 같다
/// - 메뉴가 열리면 아래 화면은 누를 수 없고 VoiceOver에서도 숨긴다 (메뉴에만 집중하게)
/// - 마지막 콘텐츠가 버튼에 가리지 않게 화면 아래에 버튼 높이만큼 여백을 둔다
/// - 탭의 첫 화면(NavigationStack의 루트)에 붙인다: 상세 화면으로 들어가면 그 화면이 위를 덮어서 버튼이 보이지 않는다
private struct RoomAddFloatingButtonModifier: ViewModifier {
    let onCreateRoom: () -> Void
    let onJoinWithCode: () -> Void

    /// 앱 전체에 내려오는 창 크기 정보 (BookPizzaApp의 AppLayoutReader). 버튼 크기와 아래 여백 계산에 사용
    @Environment(\.appWindowLayout) private var layout
    @State private var isMenuPresented = false

    func body(content: Content) -> some View {
        ZStack {
            content
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    Color.clear
                        .frame(height: RoomListAddMenuView.reservedBottomSpace(for: layout))
                        .allowsHitTesting(false)
                }
                .allowsHitTesting(!isMenuPresented)
                .accessibilityHidden(isMenuPresented)

            RoomListAddMenuView(
                isPresented: $isMenuPresented,
                onCreateRoom: onCreateRoom,
                onJoinWithCode: onJoinWithCode
            )
        }
        // 다른 탭으로 가거나 상세로 들어가면 메뉴를 닫아 둔다
        .onDisappear { isMenuPresented = false }
    }
}

extension View {
    /// 이 화면에 방 만들기·참여 플로팅 버튼(+)을 붙인다
    /// - onCreateRoom: "새 방 만들기"를 눌렀을 때
    /// - onJoinWithCode: "초대코드로 참여하기"를 눌렀을 때
    func roomAddFloatingButton(
        onCreateRoom: @escaping () -> Void,
        onJoinWithCode: @escaping () -> Void
    ) -> some View {
        modifier(RoomAddFloatingButtonModifier(onCreateRoom: onCreateRoom, onJoinWithCode: onJoinWithCode))
    }
}
