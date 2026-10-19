//
//  MyReviewListView.swift
//  BookPizza
//
//  Created by kosoobin on 10/18/26.
//

import SwiftUI

/// 내가 쓴 리뷰 전체보기 (최신순, 리뷰 내용까지 표시)
struct MyReviewListView: View {
    let viewModel: MyPageViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.titleSpacing) {
            Text("내가 쓴 리뷰")
                .font(Font.Pretendard.display)
                .tracking(Layout.displayTracking)
                .foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, Layout.horizontalPadding)

            if viewModel.reviewItems.isEmpty {
                MyPageEmptyMessageView(message: "작성한 리뷰가 없어요.", imageName: "pizza-star-broken")
            } else {
                ScrollView {
                    LazyVStack(spacing: Layout.cardSpacing) {
                        ForEach(viewModel.reviewItems) { item in
                            MyReviewCardView(item: item, style: .full)
                        }
                    }
                    .padding(.horizontal, Layout.horizontalPadding)
                    .padding(.bottom, Layout.horizontalPadding)
                }
            }
        }
        .padding(.top, Layout.topPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.surfaceCanvas)
    }
}

private extension MyReviewListView {
    enum Layout {
        static let horizontalPadding: CGFloat = 32
        static let topPadding: CGFloat = 24
        static let titleSpacing: CGFloat = 32
        static let displayTracking: CGFloat = -0.56
        static let cardSpacing: CGFloat = 12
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
