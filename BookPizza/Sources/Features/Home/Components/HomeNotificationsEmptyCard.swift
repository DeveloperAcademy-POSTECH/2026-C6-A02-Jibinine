//
//  HomeNotificationsEmptyCard.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

import SwiftUI

/// 알림 목록이 준비되기 전 빈 상태를 표시한다.
struct HomeNotificationsEmptyCard: View {
    let contentHeight: CGFloat

    var body: some View {
        HomeSectionCard(title: "알림", iconName: "bell") {
            // TODO: 알림 디자인 확정 후 목록·전체 읽기·읽음 표시를 연결한다.
            Text("새 알림이 없어요.")
                .font(Font.Pretendard.caption)
                .foregroundStyle(Color.textSecondary)
                .frame(maxWidth: .infinity)
                .frame(height: contentHeight)
        }
    }
}
