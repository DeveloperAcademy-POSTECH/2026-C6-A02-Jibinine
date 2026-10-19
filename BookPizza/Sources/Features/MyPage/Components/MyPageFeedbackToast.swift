//
//  MyPageFeedbackToast.swift
//  BookPizza
//
//  Created by kosoobin on 10/18/26.
//

import SwiftUI

/// MyPageViewModel.feedback을 화면 하단 토스트로 보여주고 2초 뒤 자동으로 닫는 modifier
/// - 마이페이지 / 위시리스트 / 책 상세에서 같은 토스트를 쓰려고 분리
/// - 사용: .myPageFeedbackToast(viewModel)
private struct MyPageFeedbackToast: ViewModifier {
    let viewModel: MyPageViewModel

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let feedback = viewModel.feedback {
                    BookcaseFeedbackView(message: feedback.message)
                        .padding(.bottom, Layout.bottomPadding)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: Layout.animationDuration), value: viewModel.feedback?.id)
            // 새 토스트가 뜰 때마다(id가 바뀔 때마다) 이전 대기는 취소되고 다시 2초 대기
            .task(id: viewModel.feedback?.id) {
                guard let feedback = viewModel.feedback else { return }
                do {
                    try await Task.sleep(for: .seconds(Layout.displayDuration))
                } catch {
                    return
                }
                viewModel.dismissFeedback(id: feedback.id)
            }
    }
}

private extension MyPageFeedbackToast {
    enum Layout {
        static let bottomPadding: CGFloat = 12
        static let displayDuration: Double = 2
        static let animationDuration: Double = 0.2
    }
}

extension View {
    func myPageFeedbackToast(_ viewModel: MyPageViewModel) -> some View {
        modifier(MyPageFeedbackToast(viewModel: viewModel))
    }
}
