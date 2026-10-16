//
//  RoomBookDetailView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/16/26.
//

import SwiftUI

/// 책장의 상세 모달을 한 권으로 재사용하는 방 상세의 목적지.
struct RoomBookDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: RoomBookDetailViewModel

    private let services: AppServices

    init(bookID: Book.ID, userID: AppUser.ID, services: AppServices) {
        self.services = services
        _viewModel = State(initialValue: RoomBookDetailViewModel(
            bookID: bookID,
            userID: userID,
            bookService: services.book,
            userService: services.user
        ))
    }

    var body: some View {
        Group {
            if let book = viewModel.book, viewModel.loadState == .loaded {
                BookDetailPresentationView(
                    books: [book],
                    initialBookID: book.id,
                    userID: viewModel.userID,
                    services: services,
                    isWishlisted: { _ in viewModel.isWishlisted },
                    isWishlistUpdating: { _ in viewModel.isWishlistUpdating },
                    onToggleWishlist: { _ in
                        Task { await viewModel.toggleWishlist() }
                    },
                    // TODO: 이브의 방 만들기 진입이 준비되면 선택한 책을 전달한다.
                    onStartExchangeReading: { _ in },
                    // TODO: 책 리뷰 전체보기 화면이 준비되면 책 ID로 연결한다.
                    onShowAllReviews: { _ in },
                    onVisibleBookChange: { _ in },
                    onDismiss: { dismiss() }
                )
            } else {
                loadingContent
            }
        }
        .overlay(alignment: .bottom) {
            if let feedback = viewModel.feedback {
                BookcaseFeedbackView(message: feedback.message)
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: viewModel.feedback?.id)
        .task { await viewModel.loadIfNeeded() }
        .task(id: viewModel.feedback?.id) {
            guard let feedback = viewModel.feedback else { return }
            do {
                try await Task.sleep(for: .seconds(2))
                viewModel.dismissFeedback(id: feedback.id)
            } catch {
                // 새로운 피드백이 생기거나 모달이 닫히면 기존 타이머를 취소한다.
            }
        }
    }

    private var loadingContent: some View {
        ZStack {
            Color.overlayScrim
                .ignoresSafeArea()
                .onTapGesture { dismiss() }

            VStack(spacing: 24) {
                if viewModel.loadState == .failed {
                    Text("책 정보를 불러오지 못했어요.")
                        .font(Font.Pretendard.title2)
                    Text("네트워크 연결을 확인한 후 다시 시도해 주세요.")
                        .font(Font.Pretendard.body)
                        .foregroundStyle(Color.textSecondary)
                    Button("다시 시도") {
                        Task { await viewModel.retryLoading() }
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    ProgressView()
                        .controlSize(.large)
                    Text("책 정보를 불러오는 중이에요.")
                        .font(Font.Pretendard.body)
                }

                Button("닫기") { dismiss() }
                    .font(Font.Pretendard.headline)
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(Color.textPrimary)
            .padding(32)
            .background(Color.surfaceCanvas, in: RoundedRectangle(cornerRadius: 24))
            .padding(.horizontal, 32)
        }
    }
}
