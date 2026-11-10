//
//  RoomBookDetailView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/16/26.
//

import SwiftUI

/// 책장의 상세 모달을 한 권으로 재사용하는 방 상세의 목적지.
struct RoomBookDetailView: View {
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.openRoom) private var openRoom
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverEnabled
    @State private var viewModel: RoomBookDetailViewModel
    /// "이 책으로 교환독서 시작하기" → 책을 고정한 방 만들기
    @State private var roomCreationBook: Book?
    /// 방 생성 전체 화면이 닫힌 뒤 교환독서 탭에서 열 방
    @State private var createdRoomIDToOpen: Room.ID?
    /// "리뷰 전체보기"
    @State private var reviewListItems: ReviewListItems?
    /// 진도율과 필기를 남기지 않는 EPUB 미리보기
    @State private var previewBook: Book?
    /// 미리보기를 닫은 뒤 방 만들기로 전달할 책
    @State private var pendingRoomCreationAfterPreview: Book?

    private struct ReviewListItems: Identifiable {
        let id = UUID()
        let items: [BookDetailViewModel.ReviewItem]
    }

    private let services: AppServices
    /// 시트가 내려간 뒤 커버를 닫는다 (애니메이션 없이 호출됨)
    private let onClose: () -> Void

    init(bookID: Book.ID, userID: AppUser.ID, services: AppServices, onClose: @escaping () -> Void) {
        self.services = services
        self.onClose = onClose
        _viewModel = State(initialValue: RoomBookDetailViewModel(
            bookID: bookID,
            userID: userID,
            bookService: services.book,
            userService: services.user
        ))
    }

    var body: some View {
        // 배경은 바로 덮고 시트만 올라오게 한다 (책장 상세와 같은 방식)
        BookDetailCoverContainer(onDismissed: onClose) { dismissSheet in
            detailContent(dismissSheet: dismissSheet)
        }
    }

    private func detailContent(dismissSheet: @escaping () -> Void) -> some View {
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
                    onPreviewBook: { previewBook = $0 },
                    onShowAllReviews: { _, items in reviewListItems = ReviewListItems(items: items) },
                    onVisibleBookChange: { _ in },
                    onDismiss: dismissSheet
                )
            } else {
                loadingContent(dismissSheet: dismissSheet)
            }
        }
        .overlay(alignment: .bottom) {
            if let feedback = viewModel.feedback {
                FeedbackToastView(message: feedback.message)
                    // 토스트는 표시될 때 한 번 읽어 주므로 탐색에서는 건너뛴다.
                    .accessibilityHidden(true)
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: viewModel.feedback?.id)
        .onChange(of: viewModel.feedback?.id) { _, _ in
            guard isVoiceOverEnabled, let feedback = viewModel.feedback else { return }
            AccessibilityNotification.Announcement(feedbackAnnouncement(for: feedback.kind)).post()
        }
        // 책을 고정한 방 만들기. 생성 완료 후에는 새 방 상세로 이동한다.
        .fullScreenCover(
            item: $roomCreationBook,
            onDismiss: openCreatedRoomIfNeeded
        ) { book in
            RoomCreationFlowView(
                userID: viewModel.userID,
                services: services,
                initialBook: book,
                bookSelectionPolicy: .locked,
                onDismiss: { roomCreationBook = nil },
                onEnterRoom: { room in
                    createdRoomIDToOpen = room.id
                    roomCreationBook = nil
                }
            )
            .environment(\.services, services)
        }
        .fullScreenCover(item: $reviewListItems) { list in
            NavigationStack {
                BookReviewListView(reviewItems: list.items)
            }
        }
        .fullScreenCover(
            item: $previewBook,
            onDismiss: presentRoomCreationAfterPreviewIfNeeded
        ) { book in
            BookPreviewView(
                book: book,
                documentService: services.bookDocument,
                onStartExchangeReading: {
                    pendingRoomCreationAfterPreview = book
                    previewBook = nil
                }
            )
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

    private func feedbackAnnouncement(for kind: RoomBookDetailViewModel.Feedback.Kind) -> String {
        switch kind {
        case .wishlistAdded: voiceOver("books.wishlist.addedFeedback", "위시리스트에 추가되었어요.")
        case .wishlistRemoved: voiceOver("books.wishlist.removedFeedback", "위시리스트에서 삭제되었어요.")
        case .wishlistUpdateFailed: voiceOver("books.wishlist.failed", "위시리스트를 변경하지 못했어요.")
        }
    }

    /// 방 생성 화면과 방 상세 전환이 겹치지 않도록 모달 종료 후 이동
    private func openCreatedRoomIfNeeded() {
        guard let createdRoomIDToOpen else { return }
        self.createdRoomIDToOpen = nil
        openRoom(createdRoomIDToOpen)
    }

    /// 미리보기 전체 화면이 닫힌 뒤 동일한 책을 고정한 방 만들기를 연다.
    private func presentRoomCreationAfterPreviewIfNeeded() {
        guard let pendingRoomCreationAfterPreview else { return }
        self.pendingRoomCreationAfterPreview = nil
        roomCreationBook = pendingRoomCreationAfterPreview
    }

    private func loadingContent(dismissSheet: @escaping () -> Void) -> some View {
        ZStack {
            // 배경 Scrim은 BookDetailCoverContainer가 깔고, 여기서는 빈 곳 탭만 받는다
            Color.clear
                .ignoresSafeArea()
                .contentShape(.rect)
                .onTapGesture(perform: dismissSheet)

            VStack(spacing: 24) {
                if viewModel.loadState == .failed {
                    Text("책 정보를 불러오지 못했어요.")
                        .font(Font.Pretendard.title2)
                        .accessibilityLabel(voiceOver("books.details.loadFailed", "책 정보를 불러오지 못했어요."))
                    Text("네트워크 연결을 확인한 후 다시 시도해 주세요.")
                        .font(Font.Pretendard.body)
                        .foregroundStyle(Color.textSecondary)
                        .accessibilityLabel(voiceOver("books.library.checkConnection", "네트워크 연결을 확인한 후 다시 시도해 주세요."))
                    Button("다시 시도") {
                        Task { await viewModel.retryLoading() }
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityLabel(voiceOver("room.list.loading.retry", "다시 시도"))
                } else {
                    ProgressView()
                        .controlSize(.large)
                    Text("책 정보를 불러오는 중이에요.")
                        .font(Font.Pretendard.body)
                        .accessibilityLabel(voiceOver("books.details.loading", "책 정보를 불러오는 중이에요."))
                }

                Button("닫기", action: dismissSheet)
                    .font(Font.Pretendard.headline)
                    .accessibilityLabel(voiceOver("creation.close", "닫기"))
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(Color.textPrimary)
            .padding(32)
            .background(Color.surfaceCanvas, in: RoundedRectangle(cornerRadius: 24))
            .padding(.horizontal, windowLayout.horizontalPadding)
        }
    }
}
