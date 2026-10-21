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
    /// "이 책으로 교환독서 시작하기" → 책을 고정한 방 만들기
    @State private var roomCreationBook: Book?
    /// "리뷰 전체보기"
    @State private var reviewListItems: ReviewListItems?

    private struct ReviewListItems: Identifiable {
        let id = UUID()
        let items: [BookDetailViewModel.ReviewItem]
    }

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
                    onStartExchangeReading: { roomCreationBook = $0 },
                    onShowAllReviews: { _, items in reviewListItems = ReviewListItems(items: items) },
                    onVisibleBookChange: { _ in },
                    onDismiss: { dismiss() }
                )
            } else {
                loadingContent
            }
        }
        .overlay(alignment: .bottom) {
            if let feedback = viewModel.feedback {
                FeedbackToastView(message: feedback.message)
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: viewModel.feedback?.id)
        // 책장과 같은 방식: 책을 고정한 방 만들기 (입장하기를 누르면 닫고 책 상세로 돌아옴)
        .fullScreenCover(item: $roomCreationBook) { book in
            RoomCreationFlowView(
                userID: viewModel.userID,
                services: services,
                initialBook: book,
                bookSelectionPolicy: .locked,
                onDismiss: { roomCreationBook = nil },
                onEnterRoom: { _ in roomCreationBook = nil }
            )
            .environment(\.services, services)
        }
        .fullScreenCover(item: $reviewListItems) { list in
            NavigationStack {
                BookReviewListView(reviewItems: list.items)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button { reviewListItems = nil } label: {
                                Image(systemName: "chevron.left")
                            }
                            .accessibilityLabel("책 상세로 돌아가기")
                        }
                    }
            }
        }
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
