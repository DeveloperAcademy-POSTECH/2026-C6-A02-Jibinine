//
//  RoomBookDetailViewModel.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/16/26.
//

import Foundation
import Observation

/// 방에서 선택한 한 권의 책과 현재 사용자의 위시리스트 상태를 조회한다.
@MainActor
@Observable
final class RoomBookDetailViewModel {
    enum LoadState {
        case idle
        case loading
        case loaded
        case failed
    }

    struct Feedback: Identifiable {
        enum Kind {
            case wishlistAdded
            case wishlistRemoved
            case wishlistUpdateFailed
        }

        let id = UUID()
        let kind: Kind

        var message: String {
            switch kind {
            case .wishlistAdded: String(localized: "위시리스트에 추가되었어요.")
            case .wishlistRemoved: String(localized: "위시리스트에서 삭제되었어요.")
            case .wishlistUpdateFailed: String(localized: "위시리스트를 변경하지 못했어요.")
            }
        }
    }

    let userID: AppUser.ID
    private(set) var book: Book?
    private(set) var loadState: LoadState = .idle
    private(set) var isWishlisted = false
    private(set) var isWishlistUpdating = false
    private(set) var feedback: Feedback?

    private let bookID: Book.ID
    private let bookService: any BookService
    private let userService: any UserService

    init(
        bookID: Book.ID,
        userID: AppUser.ID,
        bookService: any BookService,
        userService: any UserService
    ) {
        self.bookID = bookID
        self.userID = userID
        self.bookService = bookService
        self.userService = userService
    }

    func loadIfNeeded() async {
        guard loadState == .idle else { return }
        await load()
    }

    func retryLoading() async {
        guard loadState == .failed else { return }
        await load()
    }

    func toggleWishlist() async {
        guard loadState == .loaded, let book, !isWishlistUpdating else { return }

        let wasWishlisted = isWishlisted
        isWishlisted.toggle()
        isWishlistUpdating = true
        defer { isWishlistUpdating = false }

        do {
            if wasWishlisted {
                try await userService.removeFromWishlist(userId: userID, bookId: book.id)
                feedback = Feedback(kind: .wishlistRemoved)
            } else {
                try await userService.addToWishlist(userId: userID, bookId: book.id)
                feedback = Feedback(kind: .wishlistAdded)
            }
        } catch {
            isWishlisted = wasWishlisted
            feedback = Feedback(kind: .wishlistUpdateFailed)
        }
    }

    func dismissFeedback(id: Feedback.ID) {
        guard feedback?.id == id else { return }
        feedback = nil
    }

    private func load() async {
        loadState = .loading

        do {
            async let fetchedBook = bookService.fetchBook(id: bookID)
            async let fetchedUser = userService.fetchUser(id: userID)
            let (book, user) = try await (fetchedBook, fetchedUser)
            try Task.checkCancellation()

            self.book = book
            isWishlisted = user.wishlistBookIds.contains(book.id)
            loadState = .loaded
        } catch {
            // 로딩 중 모달이 닫히면 결과를 반영하지 않고, 다시 표시될 때 조회한다.
            loadState = Task.isCancelled ? .idle : .failed
        }
    }
}
