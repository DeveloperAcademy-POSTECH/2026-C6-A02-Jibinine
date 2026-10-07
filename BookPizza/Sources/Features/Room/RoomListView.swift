//
//  RoomListView.swift
//  BookPizza
//
//  Created by kosoobin on 10/6/26.
//

import SwiftUI

/// 교환독서 탭 (방 리스트)
struct RoomListView: View {
    var body: some View {
        ScrollView {
            // TODO: 전체/진행 중/완료 필터, 방 카드 목록
        }
        .navigationTitle("교환독서")
    }
}

#Preview {
    NavigationStack {
        RoomListView()
    }
}
