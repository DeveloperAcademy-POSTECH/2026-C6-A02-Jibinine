//
//  MyPageEmptyMessageView.swift
//  BookPizza
//
//  Created by kosoobin on 10/18/26.
//

import SwiftUI

/// 전체보기 화면이 비었을 때 가운데에 보여주는 일러스트 + 문구
/// - 마이페이지 안의 회색 카드(MyPageEmptyView)와 달리 배경 없이 화면 가운데에 놓임
struct MyPageEmptyMessageView: View {
    let message: String
    let imageName: String
    var spokenMessage: String? = nil

    var body: some View {
        VStack(spacing: Layout.spacing) {
            Image(imageName)
                .resizable()
                .scaledToFit()
                .frame(width: Layout.imageSize, height: Layout.imageSize)
                .accessibilityHidden(true)

            Text(message)
                .font(Font.Pretendard.body)
                .foregroundStyle(Color.textSecondary)
                .multilineTextAlignment(.center)
                .accessibilityLabel(spokenMessage ?? message)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private extension MyPageEmptyMessageView {
    enum Layout {
        static let spacing: CGFloat = 12
        static let imageSize: CGFloat = 87
    }
}

#Preview {
    MyPageEmptyMessageView(message: "작성한 리뷰가 없어요.", imageName: "pizza-star-broken")
        .background(Color.surfaceCanvas)
}
