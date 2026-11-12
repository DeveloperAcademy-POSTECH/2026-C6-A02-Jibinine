//
//  RoomAddFloatingButton.swift
//  BookPizza
//
//  Created by kosoobin on 11/12/26.
//

import SwiftUI

/// 탭 제목의 VoiceOver 문구 (+ 버튼을 탭 제목 바로 다음에 읽게 할 때 사용)
/// - 탭 제목은 기기에 따라 다른 곳에 있다: iPhone은 위쪽 고정 헤더(로고), iPad·Duo는 본문의 큰 제목
/// - 각 탭이 이미 쓰고 있는 문구를 그대로 넘긴다 (예: phone "RETO, 책장", tablet "책장")
struct RoomAddButtonTabTitle {
    /// iPhone 고정 헤더의 VoiceOver 문구 (phoneTabHeader의 accessibilityTitle)
    let phone: String
    /// iPad·Duo 큰 제목의 VoiceOver 문구 (TabScreenTitle의 accessibilityTitle)
    let tablet: String
}

/// 방 만들기·참여 플로팅 버튼(+)을 화면에 붙이는 modifier
/// - 교환독서 탭의 + 버튼과 같은 RoomListAddMenuView를 써서 모양·위치·메뉴가 같다
/// - 메뉴가 열리면 아래 화면은 누를 수 없고 VoiceOver에서도 숨긴다 (메뉴에만 집중하게)
/// - 마지막 콘텐츠가 버튼에 가리지 않게 화면 아래에 버튼 높이만큼 여백을 둔다
/// - 탭의 첫 화면(NavigationStack의 루트)에 붙인다: 상세 화면으로 들어가면 그 화면이 위를 덮어서 버튼이 보이지 않는다
///
/// - VoiceOver 순서: 탭 제목 → + 버튼 → 본문 (교환독서 탭과 같은 순서)
///   + 버튼은 화면 맨 아래에 그려져서, 그냥 두면 본문(책 목록 등)을 다 지나야 닿는다
///   → 탭 제목(tabTitle)을 받으면, 화면의 제목 자리에 VoiceOver용 제목을 따로 두고 순서를 정한다
///   (제목 쪽에서는 anchorsAccessibilityTitle: true로 원래 제목을 VoiceOver에서 숨기고 위치만 알려 준다)
private struct RoomAddFloatingButtonModifier: ViewModifier {
    let tabTitle: RoomAddButtonTabTitle?
    /// true면 화면 아래에 버튼 높이만큼 안전 영역을 늘린다 (보통 화면)
    /// false면 늘리지 않는다: 화면 높이에 맞춰 맨 아래에 붙여 둔 내용(마이페이지 하단 링크 등)이 위로 밀리지 않게.
    ///   이때는 화면 쪽에서 스크롤 끝 여백(contentMargins)을 따로 준다
    let reservesBottomSpace: Bool
    let onCreateRoom: () -> Void
    let onJoinWithCode: () -> Void

    /// 앱 전체에 내려오는 창 크기 정보 (BookPizzaApp의 AppLayoutReader). 버튼 크기와 아래 여백 계산에 사용
    @Environment(\.appWindowLayout) private var layout
    @Environment(\.isDuoDevice) private var isDuoDevice
    @State private var isMenuPresented = false

    func body(content: Content) -> some View {
        ZStack {
            content
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    Color.clear
                        .frame(height: reservesBottomSpace ? RoomListAddMenuView.reservedBottomSpace(for: layout) : 0)
                        .allowsHitTesting(false)
                }
                .allowsHitTesting(!isMenuPresented)
                .accessibilityHidden(isMenuPresented)

            RoomListAddMenuView(
                isPresented: $isMenuPresented,
                onCreateRoom: onCreateRoom,
                onJoinWithCode: onJoinWithCode
            )
            // 제목(2) 다음, 본문(0)보다 먼저 (제목을 따로 두지 않으면 기본 순서 그대로)
            .accessibilitySortPriority(tabTitle == nil ? 0 : 1)
        }
        // 본문 안 제목의 위치(anchor)를 받아, 같은 자리에 VoiceOver용 제목을 둔다 (RoomListView와 같은 방식)
        .overlayPreferenceValue(TabScreenTitleAccessibilityAnchor.self) { anchor in
            if let tabTitle, let anchor, !isMenuPresented {
                GeometryReader { geometry in
                    let frame = geometry[anchor].intersection(CGRect(origin: .zero, size: geometry.size))
                    if !frame.isEmpty {
                        Color.clear
                            .frame(width: frame.width, height: frame.height)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(AppLayout.isPhone && !isDuoDevice ? tabTitle.phone : tabTitle.tablet)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilitySortPriority(2)
                            .position(x: frame.midX, y: frame.midY)
                    }
                }
                .allowsHitTesting(false)
            }
        }
        // sortPriority는 같은 그룹 안에서만 비교된다 → 제목·버튼·본문을 한 그룹으로 묶는다
        .accessibilityElement(children: .contain)
        // 다른 탭으로 가거나 상세로 들어가면 메뉴를 닫아 둔다
        .onDisappear { isMenuPresented = false }
    }
}

extension View {
    /// 이 화면에 방 만들기·참여 플로팅 버튼(+)을 붙인다
    /// - tabTitle: 넘기면 VoiceOver가 탭 제목 → + 버튼 → 본문 순서로 읽는다
    ///   (이때 화면의 TabScreenTitle·phoneTabHeader에 anchorsAccessibilityTitle: true를 같이 줘야 한다)
    /// - onCreateRoom: "새 방 만들기"를 눌렀을 때
    /// - onJoinWithCode: "초대코드로 참여하기"를 눌렀을 때
    /// - reservesBottomSpace: false면 화면 아래 여백을 늘리지 않는다 (위 modifier 설명 참고)
    func roomAddFloatingButton(
        tabTitle: RoomAddButtonTabTitle? = nil,
        reservesBottomSpace: Bool = true,
        onCreateRoom: @escaping () -> Void,
        onJoinWithCode: @escaping () -> Void
    ) -> some View {
        modifier(RoomAddFloatingButtonModifier(
            tabTitle: tabTitle,
            reservesBottomSpace: reservesBottomSpace,
            onCreateRoom: onCreateRoom,
            onJoinWithCode: onJoinWithCode
        ))
    }
}

// MARK: - 방 만들기·참여 흐름까지 포함한 버전 (책장·마이페이지 탭)

/// 플로팅 버튼 + 방 만들기·초대코드 참여 흐름
/// - 로그인한 경우에만 버튼을 붙인다. 게스트(로그인 전)면 화면을 그대로 둔다
/// - 방을 만들거나 참여하면 교환독서 탭으로 옮겨 그 방을 연다 (@Environment(\.openRoom), MainTabView)
///   → 책장·마이페이지에는 방 상세 화면이 없어서, 방은 교환독서 탭에서 연다
private struct RoomAddFloatingButtonWithFlowModifier: ViewModifier {
    let tabTitle: RoomAddButtonTabTitle?
    let reservesBottomSpace: Bool

    /// 로그인 상태 (RootView가 내려줌. 프리뷰처럼 없으면 nil → 버튼 없음)
    @Environment(SessionStore.self) private var session: SessionStore?

    func body(content: Content) -> some View {
        if let session, let user = session.currentUser {
            content.modifier(RoomEntryFlowModifier(
                tabTitle: tabTitle,
                reservesBottomSpace: reservesBottomSpace,
                userID: user.id,
                services: session.services
            ))
        } else {
            content
        }
    }
}

/// 로그인한 사용자의 방 만들기·초대코드 참여 흐름 (홈·교환독서 탭과 같은 흐름)
private struct RoomEntryFlowModifier: ViewModifier {
    let tabTitle: RoomAddButtonTabTitle?
    let reservesBottomSpace: Bool
    let userID: AppUser.ID
    let services: AppServices

    /// 교환독서 탭으로 옮겨 방 상세를 여는 동작 (MainTabView가 내려줌)
    @Environment(\.openRoom) private var openRoom
    @State private var showsCreation = false
    @State private var showsJoinWithCode = false
    /// 방 만들기를 마치고 "입장하기"를 누른 방 (전체 화면이 닫힌 뒤 연다)
    @State private var createdRoomIDToOpen: Room.ID?

    func body(content: Content) -> some View {
        content
            .roomAddFloatingButton(
                tabTitle: tabTitle,
                reservesBottomSpace: reservesBottomSpace,
                onCreateRoom: { showsCreation = true },
                onJoinWithCode: { showsJoinWithCode = true }
            )
            // 방 만들기 → 토핑 선택 → 초대코드. 전체 화면이 완전히 닫힌 뒤 방을 연다 (두 화면 전환이 겹치지 않게)
            .fullScreenCover(isPresented: $showsCreation, onDismiss: openCreatedRoomIfNeeded) {
                RoomCreationFlowView(
                    userID: userID,
                    services: services,
                    onDismiss: { showsCreation = false },
                    onEnterRoom: { room in
                        createdRoomIDToOpen = room.id
                        showsCreation = false
                    }
                )
                .environment(\.services, services)
            }
            // 초대코드 입력 → 토핑 선택 → 입장. joinRoomWithCode가 전체 화면이 닫힌 뒤 onEnterRoom을 부른다
            .joinRoomWithCode(
                isPresented: $showsJoinWithCode,
                userID: userID,
                services: services,
                onEnterRoom: { room in openRoom(room.id) }
            )
    }

    private func openCreatedRoomIfNeeded() {
        guard let roomID = createdRoomIDToOpen else { return }
        createdRoomIDToOpen = nil
        openRoom(roomID)
    }
}

extension View {
    /// 이 화면에 방 만들기·참여 플로팅 버튼(+)과 그 흐름을 붙인다 (로그인한 경우에만 보임)
    /// - 방을 만들거나 참여하면 교환독서 탭에서 그 방을 연다
    /// - 자기 화면 안에서 방을 여는 탭(홈)은 roomAddFloatingButton(tabTitle:onCreateRoom:onJoinWithCode:)을 쓴다
    /// - tabTitle: 위와 같음 (VoiceOver 순서). 게스트일 때는 버튼이 없으니 제목도 anchor하지 않게 주의
    func roomAddFloatingButton(
        tabTitle: RoomAddButtonTabTitle? = nil,
        reservesBottomSpace: Bool = true
    ) -> some View {
        modifier(RoomAddFloatingButtonWithFlowModifier(tabTitle: tabTitle, reservesBottomSpace: reservesBottomSpace))
    }
}
