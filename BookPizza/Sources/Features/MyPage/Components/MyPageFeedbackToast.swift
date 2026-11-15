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
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverEnabled
    let viewModel: MyPageViewModel

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                ZStack {
                    if let feedback = viewModel.feedback {
                        FeedbackToastView(message: feedback.message)
                            .accessibilityLabel(spokenMessage(for: feedback.kind))
                            .padding(.bottom, Layout.bottomPadding)
                            .reduceMotionTransition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(.easeInOut(duration: Layout.animationDuration), value: viewModel.feedback?.id)
            }
            // 토스트는 화면 아래에 잠깐 떴다 사라져서 VoiceOver 포커스가 가지 않는다 → 문구를 바로 읽어준다
            // (예: 위시리스트에서 뺐을 때 "위시리스트에서 제거되었어요.")
            .onChange(of: viewModel.feedback?.id) { _, _ in
                guard isVoiceOverEnabled, let feedback = viewModel.feedback else { return }
                AccessibilityNotification.Announcement(spokenMessage(for: feedback.kind)).post()
            }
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

    private func spokenMessage(for kind: MyPageViewModel.Feedback.Kind) -> String {
        switch kind {
        case .wishlistAdded: voiceOver("books.wishlist.addedFeedback", "위시리스트에 추가되었어요.")
        case .wishlistRemoved: voiceOver("books.wishlist.removedFeedback", "위시리스트에서 삭제되었어요.")
        case .wishlistUpdateFailed: voiceOver("books.wishlist.failed", "위시리스트를 변경하지 못했어요.")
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
