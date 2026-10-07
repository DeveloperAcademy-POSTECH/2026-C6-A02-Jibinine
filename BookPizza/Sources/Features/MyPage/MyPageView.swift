//
//  MyPageView.swift
//  BookPizza
//
//  Created by kosoobin on 10/6/26.
//

import SwiftUI

/// 마이페이지 탭
struct MyPageView: View {
    #if DEBUG
    @State private var isShowingFirestoreDebug = false
    #endif

    var body: some View {
        ScrollView {
            // TODO: 프로필, 위시리스트, 내가 쓴 리뷰
        }
        .navigationTitle("마이페이지")
        #if DEBUG
        .toolbar {
            // 개발용: Firestore 연동 테스트 화면 (출시 빌드에는 없음)
            Button("Firestore 테스트", systemImage: "flame") {
                isShowingFirestoreDebug = true
            }
        }
        .sheet(isPresented: $isShowingFirestoreDebug) {
            FirestoreDebugView()
        }
        #endif
    }
}

#Preview {
    NavigationStack {
        MyPageView()
    }
}
