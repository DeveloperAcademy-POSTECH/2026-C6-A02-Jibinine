//
//  NotificationRow.swift
//  BookPizza
//
//  Created by kosoobin on 11/13/26.
//

import SwiftUI

/// 알림 한 줄 (아이콘 + 보낸 사람·내용 + 방·책 정보). 읽은 알림은 흐리게 표시한다
/// - 알림 버튼 목록(NotificationListView)의 한 줄 (예전 홈 알림 섹션의 행을 옮겨 왔다)
/// - 더 큰 텍스트: 줄 높이를 고정하지 않고(최소 높이만), 접근성 글자 크기에서는 여러 줄로 보여준다
struct NotificationRow: View {
    let data: HomeNotificationDisplayData

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// 종류 아이콘: 기본 24, 글자 크기(본문 기준)에 맞춰 같이 커진다
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 24

    /// 접근성 글자 크기(AX1~AX5)인지. 이때는 한 줄 제한을 풀어 말줄임으로 내용이 사라지지 않게 한다
    private var isLarge: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(data.iconName)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(Color.iconAccent)
                .frame(width: iconSize, height: iconSize)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(Text(data.authorName).font(Font.Pretendard.headline))\(data.message)")
                        .font(Font.Pretendard.body)
                        .foregroundStyle(Color.textPrimary)
                        // 누가 무엇을 했는지는 끝까지 보여준다
                        .lineLimit(isLarge ? nil : 1)
                        .frame(minHeight: 20, alignment: .leading)

                    Text(data.bodyText)
                        .font(Font.Pretendard.bodySmall)
                        .foregroundStyle(Color.textSecondary)
                        // 댓글 내용은 미리보기라 크게 해도 두 줄까지만
                        .lineLimit(isLarge ? 2 : 1)
                        .frame(minHeight: 17, alignment: .leading)
                }

                if let contextText = data.contextText {
                    Text(contextText)
                        .font(Font.Pretendard.caption2)
                        .foregroundStyle(Color.textTertiary)
                        .lineLimit(isLarge ? 2 : 1)
                        .frame(minHeight: 14, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        // 아이콘과 본문만 흐리게 하고, 구분선은 그대로 유지한다.
        .opacity(data.isRead ? 0.4 : 1)
    }
}

#Preview("기본 · 더 큰 텍스트 AX5") {
    let samples: [HomeNotificationDisplayData] = [
        .init(
            id: "joined", roomId: "room", roomName: "감자 함께 읽기", bookTitle: "감자", page: nil,
            authorName: "이브", comment: "감자 함께 읽기", kind: .roomJoined
        ),
        .init(
            id: "comment", roomId: "room", roomName: "감자 함께 읽기", bookTitle: "감자", page: 102,
            authorName: "니야", comment: "너무 흥미로운 내용이야~ 댓글은 최대 한 줄만 미리보기로 보여질 거야",
            isRead: true
        )
    ]
    ScrollView {
        VStack(alignment: .leading, spacing: 24) {
            ForEach(samples) { NotificationRow(data: $0) }
            Divider()
            ForEach(samples) { NotificationRow(data: $0) }
                .dynamicTypeSize(.accessibility5)
        }
        .padding(20)
    }
    .frame(width: 420)
}
