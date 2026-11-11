//
//  HomeNotificationsView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

import SwiftUI

/// 전체 방의 알림 목록. 현재 선택한 방으로 필터링하지 않는다.
struct HomeNotificationsView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver

    private enum AccessibilityTarget {
        case menuButton, markAllAsRead
    }

    let notifications: [HomeNotificationDisplayData]
    let contentHeight: CGFloat
    @Binding var isMenuPresented: Bool
    let onMarkAllAsRead: () -> Void
    let onClearAll: () -> Void
    var onOpenNotification: (HomeNotificationDisplayData) -> Void = { _ in }
    @State private var notificationContentHeight: CGFloat = 0
    @State private var isConfirmingDelete = false
    @AccessibilityFocusState(for: .voiceOver) private var accessibilityFocus: AccessibilityTarget?

    var body: some View {
        HomeSectionCard(
            title: "알림",
            accessibilityTitle: voiceOver("home.section.notifications", "알림"),
            iconName: "bell"
        ) {
            if !notifications.isEmpty {
                Button {
                    isMenuPresented.toggle()
                } label: {
                    Image("more")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(Color.iconPrimary)
                        .frame(width: 24, height: 24)
                        .accessibilityHidden(true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(voiceOver("home.notifications.menu", "알림 메뉴"))
                .accessibilityValue(isMenuPresented
                    ? voiceOver("home.notifications.menu.expanded", "펼쳐짐")
                    : voiceOver("home.notifications.menu.collapsed", "접힘"))
                .accessibilityFocused($accessibilityFocus, equals: .menuButton)
            }
        } content: {
            if notifications.isEmpty {
                Text("새 알림이 없어요.")
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: contentHeight)
                    .accessibilityLabel(voiceOver("home.notifications.empty", "새 알림이 없어요."))
            } else {
                notificationList
                    .accessibilityHidden(isMenuPresented)
            }
        }
        .overlay(alignment: .topTrailing) {
            if isMenuPresented, !notifications.isEmpty {
                VStack(spacing: 0) {
                    Button {
                        closeMenu()
                        onMarkAllAsRead()
                    } label: {
                        Text("모두 읽기")
                            .font(Font.Pretendard.headline)
                            .foregroundStyle(Color.textPrimary)
                            .frame(width: 120, height: 52)
                    }
                    .accessibilityLabel(voiceOver("home.notifications.markAllRead", "모두 읽기"))
                    .accessibilityFocused($accessibilityFocus, equals: .markAllAsRead)

                    Divider()
                        .overlay(Color.borderList)

                    Button(role: .destructive) {
                        isMenuPresented = false
                        isConfirmingDelete = true
                    } label: {
                        Text("모두 지우기")
                            .font(Font.Pretendard.headline)
                            .foregroundStyle(Color.textError)
                            .frame(width: 120, height: 52)
                    }
                    .accessibilityLabel(voiceOver("home.notifications.clearAll", "모두 지우기"))
                }
                .frame(width: 120)
                .background(Color.surfaceInput, in: RoundedRectangle(cornerRadius: 16))
                .buttonStyle(.plain)
                .padding(.top, 46)
                .padding(.trailing, 20)
                .accessibilityElement(children: .contain)
                .accessibilityAction(.escape, closeMenu)
                .task { accessibilityFocus = .markAllAsRead }
            }
        }
        .accessibilityElement(children: .contain)
        .alert(voiceOver("alert.clearNotifications.title", "알림을 모두 지울까요?"), isPresented: $isConfirmingDelete) {
            Button(voiceOver("alert.cancel", "취소"), role: .cancel) { accessibilityFocus = .menuButton }
            Button(voiceOver("alert.clearNotifications.clear", "지우기"), role: .destructive) {
                onClearAll()
            }
        } message: {
            Text(voiceOver("alert.clearNotifications.message", "이 기기의 홈 알림 목록에서 모두 지워요. 새로 도착하는 알림은 계속 표시돼요."))
        }
        .onChange(of: notifications.isEmpty) { _, isEmpty in
            if isEmpty {
                isMenuPresented = false
                isConfirmingDelete = false
            }
        }
        .onDisappear {
            isMenuPresented = false
            isConfirmingDelete = false
        }
    }

    private func closeMenu() {
        isMenuPresented = false
        accessibilityFocus = .menuButton
    }

    private var notificationList: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(notifications) { notification in
                    Button { onOpenNotification(notification) } label: {
                        HomeNotificationRow(data: notification)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(notification.accessibilityLabel(using: voiceOver))
                    .accessibilityValue(notification.isRead
                        ? voiceOver("home.notification.read", "읽음 상태: 읽음")
                        : voiceOver("home.notification.unread", "읽음 상태: 읽지 않음"))
                    .accessibilityHint(notification.kind == .roomJoined
                        ? voiceOver("room.detail.hint", "방 상세 보기")
                        : voiceOver("home.notification.discussionHint", "대화의 장 보기"))
                    .padding(EdgeInsets(top: 12, leading: 8, bottom: 20, trailing: 8))

                    if notification.id != notifications.last?.id {
                        Divider()
                            .overlay(Color.borderList)
                            .padding(.bottom, 10)
                    }
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                notificationContentHeight = height
            }
        }
        // 알림 개수와 관계없이 레이아웃별 높이를 유지하고, 내용이 넘칠 때만 안쪽에서 스크롤한다.
        .frame(height: contentHeight)
        .scrollDisabled(notificationContentHeight <= contentHeight)
    }
}

private struct HomeNotificationRow: View {
    let data: HomeNotificationDisplayData

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(data.iconName)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(Color.iconAccent)
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(Text(data.authorName).font(Font.Pretendard.headline))\(data.message)")
                        .font(Font.Pretendard.body)
                        .foregroundStyle(Color.textPrimary)
                        .lineLimit(1)
                        .frame(height: 20, alignment: .leading)

                    Text(data.bodyText)
                        .font(Font.Pretendard.bodySmall)
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(1)
                        .frame(height: 17, alignment: .leading)
                }

                if let contextText = data.contextText {
                    Text(contextText)
                        .font(Font.Pretendard.caption2)
                        .foregroundStyle(Color.textTertiary)
                        .lineLimit(1)
                        .frame(height: 14, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        // 아이콘과 본문만 흐리게 하고, 구분선은 그대로 유지한다.
        .opacity(data.isRead ? 0.4 : 1)
    }
}

#if DEBUG
#Preview("홈 알림 · 종류별 아이콘", traits: .sizeThatFitsLayout) {
    @Previewable @State var isMenuPresented = false
    @Previewable @State var notifications: [HomeNotificationDisplayData] = [
        .init(id: "preview-comment", roomId: "preview-room", roomName: "함께 읽는 방",
              bookTitle: Book.mock.title, page: 42, authorName: "니야",
              comment: "저도 이 문장이 기억에 남았어요.", kind: .commentOnOwnDiscussion),
        .init(id: "preview-member", roomId: "preview-room", roomName: "함께 읽는 방",
              bookTitle: Book.mock.title, page: nil, authorName: "이브",
              comment: "", kind: .roomJoined),
        .init(id: "preview-discussion", roomId: "preview-room", roomName: "함께 읽는 방",
              bookTitle: Book.mock.title, page: 56, authorName: "빈",
              comment: "이 장면을 어떻게 읽으셨나요?", kind: .discussionCreated)
    ]
    let _ = RoomPreviewFonts.registerIfNeeded()

    HomeNotificationsView(
        notifications: notifications,
        contentHeight: 250,
        isMenuPresented: $isMenuPresented,
        onMarkAllAsRead: {
            for index in notifications.indices { notifications[index].isRead = true }
        },
        onClearAll: { notifications.removeAll() }
    )
    .frame(width: 600)
    .padding(32)
    .background(Color.surfaceCanvas)
    .preferredColorScheme(.light)
}
#endif
