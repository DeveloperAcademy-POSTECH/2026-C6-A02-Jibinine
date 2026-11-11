//
//  MyPageEmptyView.swift
//  BookPizza
//
//  Created by kosoobin on 10/17/26.
//

import SwiftUI

/// 마이페이지 섹션이 비었을 때 보여주는 회색 카드
/// - 일러스트, 버튼은 선택 (위시리스트: 일러스트 + 버튼 / 리뷰: 문구만)
struct MyPageEmptyView: View {
    let message: String
    /// 문구 위 일러스트 에셋 이름 (없으면 생략)
    var imageName: String?
    /// 하단 버튼 제목 (없으면 버튼 생략)
    var buttonTitle: String?
    /// VoiceOver 힌트: 버튼을 누르면 어디로 가는지 (없으면 생략)
    var buttonHint: String?
    var spokenMessage: String? = nil
    var spokenButtonTitle: String? = nil
    var action: () -> Void = {}

    private var cardCornerRadius: CGFloat {
        buttonTitle == nil ? Layout.cornerRadius : 12 + Layout.padding
    }

    var body: some View {
        VStack(spacing: Layout.sectionSpacing) {
            VStack(spacing: Layout.messageSpacing) {
                if let imageName {
                    Image(imageName)
                        .resizable()
                        .scaledToFit()
                        .frame(width: Layout.imageSize, height: Layout.imageSize)
                        .accessibilityHidden(true)
                }

                Text(message)
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textSecondary)
                    .multilineTextAlignment(.center)
                    .accessibilityLabel(spokenMessage ?? message)
            }

            if let buttonTitle {
                Button(buttonTitle, action: action)
                    .buttonStyle(.primary(cornerRadius: 12))
                    .accessibilityLabel(spokenButtonTitle ?? buttonTitle)
                    .accessibilityHint(buttonHint ?? "")
            }
        }
        .padding(Layout.padding)
        .frame(maxWidth: .infinity, minHeight: Layout.minimumHeight)
        .background(Color.surfaceCard, in: .rect(cornerRadius: cardCornerRadius))
    }
}

private extension MyPageEmptyView {
    enum Layout {
        static let sectionSpacing: CGFloat = 20
        static let messageSpacing: CGFloat = 12
        static let imageSize: CGFloat = 87
        static let padding: CGFloat = 20
        /// 문구만 있을 때의 카드 높이 (리뷰 비었을 때)
        static let minimumHeight: CGFloat = 80
        static let cornerRadius: CGFloat = 16
    }
}

#Preview {
    VStack(spacing: 32) {
        MyPageEmptyView(
            message: "위시리스트가 비어 있어요.",
            imageName: "pizza-heart-broken",
            buttonTitle: "책 살펴보기"
        )
        MyPageEmptyView(message: "작성한 리뷰가 없어요.")
    }
    .padding(32)
    .background(Color.surfaceCanvas)
}
