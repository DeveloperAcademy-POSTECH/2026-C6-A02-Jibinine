//
//  WishlistBookDetailCover.swift
//  BookPizza
//
//  Created by kosoobin on 10/18/26.
//

import SwiftUI

/// 위시리스트 책을 눌렀을 때 띄울 책 상세 정보
/// - books: 연 순간의 위시리스트를 복사해 둠 (상세에서 하트를 꺼도 좌우 넘기기 목록이 갑자기 줄지 않도록)
struct WishlistBookDetailSelection: Identifiable {
    let id: UUID
    let books: [Book]
    let visibleBookID: Book.ID

    init(books: [Book], initialBookID: Book.ID) {
        id = UUID()
        self.books = books
        visibleBookID = initialBookID
    }

    private init(id: UUID, books: [Book], visibleBookID: Book.ID) {
        self.id = id
        self.books = books
        self.visibleBookID = visibleBookID
    }

    /// 전체 화면 표시 ID는 유지하고 현재 보이는 책만 갱신한다.
    func updatingVisibleBookID(_ bookID: Book.ID) -> Self {
        guard books.contains(where: { $0.id == bookID }) else { return self }
        return Self(id: id, books: books, visibleBookID: bookID)
    }
}

/// 책장과 같은 책 상세(BookDetailPresentationView)를 전체 화면으로 띄우는 modifier
/// - 사용: .wishlistBookDetail(selection: $detailSelection, viewModel: viewModel)
private struct WishlistBookDetailCover: ViewModifier {
    @Environment(SessionStore.self) private var session
    @Environment(\.openRoom) private var openRoom
    @Environment(BookDetailOverlayCoordinator.self) private var detailOverlay
    @Binding var selection: WishlistBookDetailSelection?
    @State private var pendingReviewListPresentation: ReviewListPresentation?
    @State private var reviewListPresentation: ReviewListPresentation?
    @State private var pendingRoomCreationBook: Book?
    @State private var roomCreationBook: Book?
    @State private var pendingPreviewBook: Book?
    @State private var previewBook: Book?
    @State private var createdRoomIDToOpen: Room.ID?
    let viewModel: MyPageViewModel

    func body(content: Content) -> some View {
        content
            .onChange(of: selection?.id, initial: true) { _, _ in
                presentSelectionIfNeeded()
                // 배경은 바로 덮고 시트만 올라오게 한다 (책장 상세와 같은 방식)
            }
            .fullScreenCover(item: $reviewListPresentation) { presentation in
                NavigationStack {
                    BookReviewListView(reviewItems: presentation.reviewItems)
                }
            }
            .fullScreenCover(
                item: $previewBook,
                onDismiss: presentPendingDestinationIfNeeded
            ) { book in
                BookPreviewView(
                    book: book,
                    documentService: session.services.bookDocument,
                    onStartExchangeReading: {
                        pendingRoomCreationBook = book
                        previewBook = nil
                    }
                )
            }
            .fullScreenCover(
                item: $roomCreationBook,
                onDismiss: openCreatedRoomIfNeeded
            ) { book in
                RoomCreationFlowView(
                    userID: viewModel.userId,
                    services: session.services,
                    initialBook: book,
                    bookSelectionPolicy: .locked,
                    onDismiss: { roomCreationBook = nil },
                    onEnterRoom: { room in
                        createdRoomIDToOpen = room.id
                        roomCreationBook = nil
                    }
                )
            }
    }

    /// 상세 화면의 수평 페이징과 선택 상태를 동기화한다.
    private func presentSelectionIfNeeded() {
        guard let selection, detailOverlay.content == nil else { return }

        detailOverlay.present {
            BookDetailPresentationView(
                books: selection.books,
                initialBookID: selection.visibleBookID,
                userID: viewModel.userId,
                services: session.services,
                isWishlisted: { viewModel.isWishlisted($0) },
                isWishlistUpdating: { viewModel.isUpdatingWishlist($0) },
                onToggleWishlist: { book in
                    Task { await viewModel.toggleWishlist(book) }
                },
                onStartExchangeReading: { book in
                    pendingRoomCreationBook = book
                    detailOverlay.dismiss()
                },
                onPreviewBook: { book in
                    pendingPreviewBook = book
                    detailOverlay.dismiss()
                },
                onShowAllReviews: { book, reviewItems in
                    pendingReviewListPresentation = ReviewListPresentation(
                        bookID: book.id,
                        reviewItems: reviewItems
                    )
                    detailOverlay.dismiss()
                },
                onVisibleBookChange: updateVisibleBook,
                onDismiss: detailOverlay.dismiss
            )
            .myPageFeedbackToast(viewModel)
        } onDismissCompleted: {
            self.selection = nil
            presentPendingDestinationIfNeeded()
        }
    }

    private func updateVisibleBook(_ bookID: Book.ID) {
        selection = selection?.updatingVisibleBookID(bookID)
    }

    /// 책 상세가 완전히 닫힌 뒤 대기 중인 다음 화면을 연다.
    private func presentPendingDestinationIfNeeded() {
        if let pendingPreviewBook {
            self.pendingPreviewBook = nil
            previewBook = pendingPreviewBook
            return
        }

        if let pendingReviewListPresentation {
            self.pendingReviewListPresentation = nil
            reviewListPresentation = pendingReviewListPresentation
            return
        }

        guard let pendingRoomCreationBook else { return }
        self.pendingRoomCreationBook = nil
        roomCreationBook = pendingRoomCreationBook
    }

    /// 방 생성 화면과 방 상세 전환이 겹치지 않도록 모달 종료 후 이동한다.
    private func openCreatedRoomIfNeeded() {
        guard let createdRoomIDToOpen else { return }
        self.createdRoomIDToOpen = nil
        openRoom(createdRoomIDToOpen)
    }

    private struct ReviewListPresentation: Identifiable {
        let bookID: Book.ID
        let reviewItems: [BookDetailViewModel.ReviewItem]

        var id: Book.ID { bookID }
    }
}

extension View {
    func wishlistBookDetail(
        selection: Binding<WishlistBookDetailSelection?>,
        viewModel: MyPageViewModel
    ) -> some View {
        modifier(WishlistBookDetailCover(selection: selection, viewModel: viewModel))
    }
}
