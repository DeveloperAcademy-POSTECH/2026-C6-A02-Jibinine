//
//  NotificationRow.swift
//  BookPizza
//
//  Created by kosoobin on 11/13/26.
//

import SwiftUI

/// 알림 한 줄 (아이콘 + 보낸 사람·내용 + 방·책 정보). 읽은 알림은 흐리게 표시한다
/// - 원래 HomeNotificationsView 안에 있던 행을 알림 버튼 목록(NotificationListView)과 같이 쓰려고 옮겼다
struct NotificationRow: View {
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
