//
//  RoomListAddMenuView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/13/26.
//

import SwiftUI

/// 방 목록의 플러스 메뉴. 화면 이동은 선택한 항목의 콜백으로 전달한다.
struct RoomListAddMenuView: View {
    @Environment(\.appWindowLayout) private var windowLayout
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
                Button {
                    isPresented = false
                } label: {
                    Color.overlayScrim
                        .ignoresSafeArea()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("메뉴 닫기")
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
        .accessibilityAction(.escape) {
            isPresented = false
        }
    }

    private var menu: some View {
        VStack(spacing: 8) {
            menuButton(title: "새 방 만들기", icon: "book", action: onCreateRoom)
            menuButton(title: "초대코드로 참여하기", icon: "invite", action: onJoinWithCode)
        }
        .frame(width: 230)
    }

    private var addButton: some View {
        Group {
            if windowLayout.usesCompactLayout {
                Button {
                    isPresented.toggle()
                } label: {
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
        .accessibilityLabel(isPresented ? "방 만들기·참여 메뉴 닫기" : "방 만들기·참여 메뉴 열기")
        .accessibilityValue(isPresented ? "펼쳐짐" : "접힘")
    }

    private var tabletAddButton: some View {
        Button {
            isPresented.toggle()
        } label: {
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
                    .frame(width: 24, height: 24)
                    .accessibilityHidden(true)
                Text(title)
                    .font(Font.Pretendard.headline)
                    .foregroundStyle(Color.textAccent)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .frame(width: 230, height: 52)
            .background(Color.surfaceCard, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(RoomListAddMenuButtonStyle())
    }
}

private struct RoomListAddMenuButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
