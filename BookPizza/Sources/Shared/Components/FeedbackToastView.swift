//
//  FeedbackToastView.swift
//  BookPizza
//

import SwiftUI

/// 기능 작업 결과를 화면 하단에 안내하는 공통 Toast
struct FeedbackToastView: View {
    let message: String

    var body: some View {
        Text(message)
            .font(Font.Pretendard.body)
            .foregroundStyle(Color.textOnAccent)
            .padding(Layout.contentPadding)
            .fixedSize(horizontal: true, vertical: true)
            .background {
                RoundedRectangle(cornerRadius: Layout.cornerRadius)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: Layout.cornerRadius)
                            .fill(Color.overlayScrim)
                    }
            }
            .accessibilityLabel(message)
    }
}

private extension FeedbackToastView {
    enum Layout {
        static let contentPadding: CGFloat = 20
        static let cornerRadius: CGFloat = 16
    }
}

#Preview {
    FeedbackToastView(message: "위시리스트에 추가되었어요.")
        .padding()
}
