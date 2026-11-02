//
//  RoomCreationViewModel.swift
//  BookPizza
//

import Foundation
import Observation

/// 방 생성 전 입력값과 책 선택 흐름 관리
@MainActor
@Observable
final class RoomCreationViewModel {
    enum BookSelectionPolicy: Equatable {
        case editable
        case locked
    }

    enum BookSelectionMode: Equatable {
        case wishlist
        case search
    }

    enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case failed
    }

    enum SearchState: Equatable {
        case idle
        case searching
        case failed
    }

    private(set) var wishlistBooks: [Book] = []
    private(set) var allBooks: [Book] = []
    private(set) var searchResults: [Book] = []
    private(set) var selectedBook: Book?
    private(set) var wishlistLoadState: LoadState = .idle
    private(set) var allBooksLoadState: LoadState = .idle
    private(set) var searchState: SearchState = .idle

    private(set) var roomName = ""
    private(set) var selectedRoomMode: RoomMode
    let bookSelectionPolicy: BookSelectionPolicy
    var selectionMode: BookSelectionMode = .wishlist
    private(set) var searchText = ""
    private(set) var searchField: BookSearchField = .title

    static let maximumRoomNameLength = 10

    var canProceed: Bool {
        !trimmedRoomName.isEmpty && selectedBook != nil
    }

    var searchResultCount: Int {
        searchResults.count
    }

    private let userID: AppUser.ID
    private let bookService: any BookService
    private let userService: any UserService
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var searchRevision = 0

    init(
        userID: AppUser.ID,
        bookService: any BookService,
        userService: any UserService,
        roomName: String = "",
        selectedRoomMode: RoomMode = .basic,
        selectedBook: Book? = nil,
        bookSelectionPolicy: BookSelectionPolicy = .editable,
        selectionMode: BookSelectionMode = .wishlist
    ) {
        self.userID = userID
        self.bookService = bookService
        self.userService = userService
        self.roomName = String(roomName.prefix(Self.maximumRoomNameLength))
        self.selectedRoomMode = selectedRoomMode
        self.selectedBook = selectedBook
        self.bookSelectionPolicy = bookSelectionPolicy
        self.selectionMode = bookSelectionPolicy == .locked ? .wishlist : selectionMode
    }

    /// AppServices의 Mock 또는 Firestore 구현체 단위 주입
    convenience init(
        userID: AppUser.ID,
        services: AppServices,
        roomName: String = "",
        selectedRoomMode: RoomMode = .basic,
        selectedBook: Book? = nil,
        bookSelectionPolicy: BookSelectionPolicy = .editable,
        selectionMode: BookSelectionMode = .wishlist
    ) {
        self.init(
            userID: userID,
            bookService: services.book,
            userService: services.user,
            roomName: roomName,
            selectedRoomMode: selectedRoomMode,
            selectedBook: selectedBook,
            bookSelectionPolicy: bookSelectionPolicy,
            selectionMode: selectionMode
        )
    }

    /// 최대 글자 수를 적용한 방 이름 갱신
    func updateRoomName(_ name: String) {
        roomName = String(name.prefix(Self.maximumRoomNameLength))
    }

    /// 방 생성 시 사용할 교환독서 기능 모드 선택
    func selectRoomMode(_ mode: RoomMode) {
        selectedRoomMode = mode
    }

    /// 로그인 사용자의 위시리스트와 앱 전체 책 목록을 함께 조회
    func loadIfNeeded() async {
        guard bookSelectionPolicy == .editable else { return }
        guard wishlistLoadState == .idle, allBooksLoadState == .idle else { return }
        await loadBooks()
    }

    /// 위시리스트 또는 전체 책 목록을 불러오지 못했을 때 재시도
    func retryLoading() async {
        guard bookSelectionPolicy == .editable else { return }
        await loadBooks()
    }

    /// 화면 이탈 시 예약 검색 해제
    func cancelPendingTasks() {
        cancelScheduledSearch()
    }

    private func loadBooks() async {
        wishlistLoadState = .loading
        allBooksLoadState = .loading

        async let userRequest = try? userService.fetchUser(id: userID)
        async let booksRequest = try? bookService.fetchBooks()
        let (user, books) = await (userRequest, booksRequest)

        if let books {
            allBooks = books
            allBooksLoadState = .loaded
        } else {
            allBooks = []
            allBooksLoadState = .failed
        }

        if let user, let books {
            let bookByID = Dictionary(uniqueKeysWithValues: books.map { ($0.id, $0) })
            wishlistBooks = user.wishlistBookIds.compactMap { bookByID[$0] }
            wishlistLoadState = .loaded
        } else {
            wishlistBooks = []
            wishlistLoadState = .failed
        }
    }

    /// 카드 재선택 시 해제를 포함한 단일 책 선택
    func toggleSelection(_ book: Book) {
        guard bookSelectionPolicy == .editable else { return }
        selectedBook = selectedBook?.id == book.id ? nil : book
    }

    func clearSelection() {
        guard bookSelectionPolicy == .editable else { return }
        selectedBook = nil
    }

    /// 검색 화면 전환과 이전 검색 상태 초기화
    func setSearchPresented(_ isPresented: Bool) {
        guard bookSelectionPolicy == .editable else { return }
        selectionMode = isPresented ? .search : .wishlist

        guard !isPresented else { return }
        cancelSearch()
    }

    /// 연속 입력에 따른 서버 요청 감소용 검색 예약
    func updateSearchText(_ text: String) {
        guard bookSelectionPolicy == .editable else { return }
        searchText = text

        guard hasSearchKeyword else {
            cancelScheduledSearch()
            searchResults = []
            searchState = .idle
            return
        }

        scheduleSearch()
    }

    /// 검색 기준 변경 후 현재 검색어 즉시 재검색
    func selectSearchField(_ field: BookSearchField) {
        guard bookSelectionPolicy == .editable else { return }
        guard searchField != field else { return }
        searchField = field
        guard hasSearchKeyword else { return }
        scheduleSearch(delay: .zero)
    }

    func retrySearch() {
        guard bookSelectionPolicy == .editable else { return }
        guard hasSearchKeyword else { return }
        scheduleSearch(delay: .zero)
    }

    var trimmedRoomName: String {
        roomName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasSearchKeyword: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func cancelSearch() {
        cancelScheduledSearch()
        searchText = ""
        searchResults = []
        searchState = .idle
    }

    private func scheduleSearch(delay: Duration = .milliseconds(300)) {
        searchTask?.cancel()
        searchRevision += 1
        let revision = searchRevision

        searchTask = Task { [weak self] in
            do {
                try await Task.sleep(for: delay)
                guard !Task.isCancelled else { return }
                await self?.search(revision: revision)
            } catch {
                return
            }
        }
    }

    private func cancelScheduledSearch() {
        searchTask?.cancel()
        searchTask = nil
        searchRevision += 1
    }

    private func search(revision: Int) async {
        let keyword = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return }

        searchState = .searching

        do {
            let books = try await bookService.searchBooks(keyword: keyword, by: searchField)
            guard revision == searchRevision else { return }
            searchResults = books
            searchState = .idle
        } catch is CancellationError {
            return
        } catch {
            guard revision == searchRevision else { return }
            searchResults = []
            searchState = .failed
        }
    }
}
