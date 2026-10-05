//
//  ContentView.swift
//  BookPizza
//
//  Created by kosoobin on 9/28/26.
//

import SwiftUI

struct ContentView: View {
    var body: some View {
        #if DEBUG
        // TODO: 홈 화면이 생기면 교체. 지금은 Firestore 연동 테스트용
        FirestoreDebugView()
        #else
        Text("BookPizza")
        #endif
    }
}

#Preview {
    ContentView()
}
