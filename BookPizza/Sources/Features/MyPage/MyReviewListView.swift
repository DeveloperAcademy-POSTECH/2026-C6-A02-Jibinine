//
//  MyReviewListView.swift
//  BookPizza
//
//  Created by kosoobin on 10/18/26.
//

import SwiftUI

/// 내가 쓴 리뷰 전체보기 (최신순, 리뷰 내용까지 표시)
struct MyReviewListView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    let viewModel: MyPageViewModel

    var body: some View {
        ReviewListLayout(
            title: String(localized: "내가 쓴 리뷰"),
            accessibilityTitle: voiceOver("profile.reviews.title", "내가 쓴 리뷰"),
            items: viewModel.reviewItems
        ) {
            MyPageEmptyMessageView(
                message: String(localized: "작성한 리뷰가 없어요."),
                imageName: "pizza-star-broken",
                spokenMessage: voiceOver("profile.reviews.empty", "작성한 리뷰가 없어요.")
            )
        } rowContent: { item in
            MyReviewCardView(item: item, style: .full)
        }
        // 뒤로가기를 본문 좌우 여백에 맞춘 상단 줄
        .navigationHeader()
    }
}

#Preview("데이터 있음") {
    @Previewable @State var viewModel = MyPageViewModel(userId: "user-1", services: .mock)
    NavigationStack {
        MyReviewListView(viewModel: viewModel)
    }
    .task { await viewModel.load() }
}

#Preview("비어 있음") {
    @Previewable @State var viewModel = MyPageViewModel(userId: "user-2", services: .mock)
    NavigationStack {
        MyReviewListView(viewModel: viewModel)
    }
    .task { await viewModel.load() }
}
