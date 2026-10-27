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
    @Binding var isReadMenuPresented: Bool
    let onMarkAllAsRead: () -> Void
    var onOpenNotification: (HomeNotificationDisplayData) -> Void = { _ in }

    var body: some View {
        HomeSectionCard(title: "알림", iconName: "bell", accessory: {
            if !notifications.isEmpty {
                Button {
                    isReadMenuPresented.toggle()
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
            if isReadMenuPresented, !notifications.isEmpty {
                Button {
                    isReadMenuPresented = false
                    onMarkAllAsRead()
                } label: {
                    Text("모두 읽기")
                        .font(Font.Pretendard.headline)
                        .foregroundStyle(Color.textPrimary)
                        .frame(width: 120, height: 52)
                        .background(Color.surfaceInput, in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                .padding(.top, 46)
                .padding(.trailing, 20)
            }
        }
        .onChange(of: notifications.isEmpty) { _, isEmpty in
            if isEmpty { isReadMenuPresented = false }
        }
        .onDisappear { isReadMenuPresented = false }
    }

    private var notificationList: some View {
        List {
            ForEach(notifications) { notification in
                Button { onOpenNotification(notification) } label: {
                    HomeNotificationRow(data: notification)
                        .contentShape(Rectangle())
                }
                    .buttonStyle(.plain)
                    .listRowInsets(EdgeInsets(top: 12, leading: 8, bottom: 20, trailing: 8))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden, edges: .top)
                    .listRowSeparator(notification.id == notifications.last?.id ? .hidden : .visible, edges: .bottom)
                    .listRowSeparatorTint(Color.borderList)
                    .alignmentGuide(.listRowSeparatorLeading) { _ in -8 }
                    .alignmentGuide(.listRowSeparatorTrailing) { $0.width + 8 }
            }
        }
        .listStyle(.plain)
        .listRowSpacing(10)
        .environment(\.defaultMinListRowHeight, 0)
        .contentMargins(.all, 0, for: .scrollContent)
        .scrollContentBackground(.hidden)
        // 안쪽은 스크롤하지 않고, 모든 알림을 홈 전체의 스크롤로 표시한다.
        .scrollDisabled(true)
        .frame(height: max(contentHeight, listHeight))
    }

    private var listHeight: CGFloat {
        // 본문 최소 63pt + 위아래 여백 32pt. 구분선 1pt와 행 간격 10pt는 마지막 행을 제외한다.
        CGFloat(notifications.count) * 95 + CGFloat(max(notifications.count - 1, 0)) * 11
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
            // 두 줄인 방 입장 알림도 같은 행 높이를 사용해 List의 높이 계산을 유지한다.
            .frame(maxWidth: .infinity, minHeight: 63, alignment: .topLeading)
        }
        // 아이콘과 본문만 흐리게 하고, List가 그리는 구분선은 그대로 유지한다.
        .opacity(data.isRead ? 0.4 : 1)
    }
}

#if DEBUG
#Preview("홈 알림 · 종류별 아이콘", traits: .sizeThatFitsLayout) {
    @Previewable @State var isReadMenuPresented = false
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
        contentHeight: 0,
        isReadMenuPresented: $isReadMenuPresented,
        onMarkAllAsRead: {
            for index in notifications.indices { notifications[index].isRead = true }
        }
    )
    .frame(width: 600)
    .padding(32)
    .background(Color.surfaceCanvas)
    .preferredColorScheme(.light)
}
#endif
