//
//  BookcaseView.swift
//  BookPizza
//
//  Created by kosoobin on 10/6/26.
//

import SwiftUI

/// 책장 탭
struct BookcaseView: View {
    var body: some View {
        ScrollView {
            // TODO: 책 검색, 도서 목록
        }
        .navigationTitle("책장")
    }
}

#Preview {
    NavigationStack {
        BookcaseView()
    }
}
