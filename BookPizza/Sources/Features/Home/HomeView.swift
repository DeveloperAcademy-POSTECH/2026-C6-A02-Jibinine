//
//  HomeView.swift
//  BookPizza
//
//  Created by kosoobin on 10/6/26.
//

import SwiftUI

/// 홈 탭
struct HomeView: View {
    var body: some View {
        ScrollView {
            // TODO: 진행 중인 교환독서, 알림
        }
        .navigationTitle("홈")
    }
}

#Preview {
    NavigationStack {
        HomeView()
    }
}
