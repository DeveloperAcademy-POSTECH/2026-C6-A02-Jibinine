//
//  RoomListAddMenuView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/13/26.
//

import SwiftUI

/// 방 목록의 플러스 메뉴. 화면 이동은 선택한 항목의 콜백으로 전달한다.
struct RoomListAddMenuView: View {
    private enum AccessibilityTarget {
        case addButton, createRoom
    }

    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverEnabled
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// 메뉴 항목 아이콘: 글자와 같이 커지되 1.5배까지
    @CappedScaledMetric private var menuIconSize: CGFloat = 24

    /// 메뉴 폭: 기본 230, 접근성 글자 크기에서는 화면 폭(좌우 여백 제외)까지 넓혀 글자가 잘리거나 넘치지 않게 한다
    private var menuWidth: CGFloat {
        guard dynamicTypeSize.isAccessibilitySize else { return Layout.menuWidth }
        return max(Layout.menuWidth, windowLayout.width - windowLayout.horizontalPadding * 2)
    }
    @AccessibilityFocusState(for: .voiceOver) private var accessibilityFocus: AccessibilityTarget?
    /// 마지막 카드를 플러스 버튼 위까지 스크롤할 수 있도록 확보할 공간.
    static func reservedBottomSpace(for layout: AppWindowLayout, usesSidebarLayout: Bool = false) -> CGFloat {
        let diameter: CGFloat = layout.usesCompactLayout ? 52 : 64
        return diameter + (usesSidebarLayout ? 12 : 32) + 12
    }

    @Binding var isPresented: Bool
    let onCreateRoom: () -> Void
    let onJoinWithCode: () -> Void
    var usesSidebarLayout = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if isPresented {
                Button(action: closeMenu) {
                    Color.overlayScrim
                        .ignoresSafeArea()
                }
                .buttonStyle(.plain)
                .accessibilityHidden(true)
            }

            VStack(alignment: .trailing, spacing: 12) {
                if isPresented {
                    menu
                }
                addButton
            }
            .padding(.trailing, windowLayout.horizontalPadding)
            .padding(.bottom, usesSidebarLayout ? 12 : 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        // 검색어 입력 중에도 + 버튼이 키보드 위로 따라 올라오지 않게 한다
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, closeMenu)
    }

    private var menu: some View {
        VStack(spacing: 8) {
            menuButton(title: String(localized: "새 방 만들기"), icon: "book", action: onCreateRoom)
                .accessibilityLabel(voiceOver("room.list.add.create", "새 방 만들기"))
                .accessibilityFocused($accessibilityFocus, equals: .createRoom)
            menuButton(title: String(localized: "초대코드로 참여하기"), icon: "invite", action: onJoinWithCode)
                .accessibilityLabel(voiceOver("room.list.add.join", "초대코드로 참여하기"))
        }
        .frame(width: menuWidth)
        .task {
            if isVoiceOverEnabled { accessibilityFocus = .createRoom }
        }
    }

    private var addButton: some View {
        Group {
            if windowLayout.usesCompactLayout {
                Button(action: toggleMenu) {
                    Image("plus")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(Color.iconOnAccent)
                        .frame(width: 24, height: 24)
                        .frame(width: 52, height: 52)
                        .background(Color.actionPrimaryBackground, in: Circle())
                        .contentShape(Circle())
                        .accessibilityHidden(true)
                }
                .buttonStyle(.plain)
            } else {
                tabletAddButton
            }
        }
        .accessibilityLabel(isPresented
            ? voiceOver("room.list.add.closeMenu", "방 만들기·참여 메뉴 닫기")
            : voiceOver("room.list.add.openMenu", "방 만들기·참여 메뉴 열기"))
        .accessibilityValue(isPresented
            ? voiceOver("room.list.add.expanded", "펼쳐짐")
            : voiceOver("room.list.add.collapsed", "접힘"))
        .accessibilityFocused($accessibilityFocus, equals: .addButton)
        .accessibilityHidden(!isEnabled)
    }

    private var tabletAddButton: some View {
        Button(action: toggleMenu) {
            Image("plus")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(Color.iconOnAccent)
                .frame(width: 30, height: 30)
                .padding(10)
                .accessibilityHidden(true)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.circle)
        .tint(Color.actionPrimaryBackground)
        .frame(width: 64, height: 64)
    }

    private func toggleMenu() {
        if isPresented {
            closeMenu()
        } else {
            isPresented = true
        }
    }

    private func closeMenu() {
        guard isPresented else { return }
        isPresented = false
        if isVoiceOverEnabled { accessibilityFocus = .addButton }
    }

    private func menuButton(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button {
            isPresented = false
            action()
        } label: {
            HStack(spacing: 10) {
                Image(icon)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(Color.iconAccent)
                    .frame(width: menuIconSize, height: menuIconSize)
                    .accessibilityHidden(true)
                Text(title)
                    .font(Font.Pretendard.headline)
                    .foregroundStyle(Color.textAccent)
                    .multilineTextAlignment(.leading)
            }
            // 기본 크기에서는 230×52 그대로, 글자가 커지면 줄바꿈되고 높이가 늘어난다
            .padding(.horizontal, 16)
            .padding(.vertical, ButtonLayout.verticalPadding)
            .frame(maxWidth: .infinity, minHeight: Layout.menuItemHeight)
            .background(Color.surfaceCard, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(RoomListAddMenuButtonStyle())
    }
}

private extension RoomListAddMenuView {
    enum Layout {
        static let menuWidth: CGFloat = 230
        static let menuItemHeight: CGFloat = 52
    }
}

private struct RoomListAddMenuButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
