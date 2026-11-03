//
//  HomeNotificationsView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

import SwiftUI

/// 전체 방의 알림 목록. 현재 선택한 방으로 필터링하지 않는다.
struct HomeNotificationsView: View {
    let notifications: [HomeNotificationDisplayData]
    let contentHeight: CGFloat
    @Binding var isMenuPresented: Bool
    let onMarkAllAsRead: () -> Void
    let onClearAll: () -> Void
    var onOpenNotification: (HomeNotificationDisplayData) -> Void = { _ in }
    @State private var notificationContentHeight: CGFloat = 0
    @State private var isConfirmingDelete = false

    var body: some View {
        HomeSectionCard(title: "알림", iconName: "bell", accessory: {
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
                }
                .buttonStyle(.plain)
            }
        }) {
            if notifications.isEmpty {
                Text("새 알림이 없어요.")
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: contentHeight)
            } else {
                notificationList
            }
        }
        .overlay(alignment: .topTrailing) {
            if isMenuPresented, !notifications.isEmpty {
                VStack(spacing: 0) {
                    Button {
                        isMenuPresented = false
                        onMarkAllAsRead()
                    } label: {
                        Text("모두 읽기")
                            .font(Font.Pretendard.headline)
                            .foregroundStyle(Color.textPrimary)
                            .frame(width: 120, height: 52)
                    }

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
                }
                .frame(width: 120)
                .background(Color.surfaceInput, in: RoundedRectangle(cornerRadius: 16))
                .buttonStyle(.plain)
                .padding(.top, 46)
                .padding(.trailing, 20)
            }
        }
        .alert("알림을 모두 지울까요?", isPresented: $isConfirmingDelete) {
            Button("취소", role: .cancel) {}
            Button("지우기", role: .destructive) {
                onClearAll()
            }
        } message: {
            Text("이 기기의 홈 알림 목록에서 모두 지워요. 새로 도착하는 알림은 계속 표시돼요.")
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

    private var notificationList: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(notifications) { notification in
                    Button { onOpenNotification(notification) } label: {
                        HomeNotificationRow(data: notification)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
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
        // 내용이 짧으면 높이를 줄이고, 레이아웃별 제한을 넘을 때만 안쪽에서 스크롤한다.
        .frame(height: min(contentHeight, notificationContentHeight > 0 ? notificationContentHeight : contentHeight))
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
