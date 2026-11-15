import SwiftUI

/// 공개 책 카탈로그와 기존 책 상세·위시리스트·미리보기·방 생성 흐름을 홈 큐레이션에 연결한다.
struct HomeRecommendationsView: View {
    @Environment(BookDetailOverlayCoordinator.self) private var detailOverlay
    @Environment(\.openRoom) private var openRoom
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var viewModel: BookcaseViewModel
    @State private var showsAuthenticationAlert = false
    @State private var pendingPreview: Book?
    @State private var preview: Book?
    @State private var pendingCreation: Book?
    @State private var creation: Book?
    @State private var pendingReviews: ReviewListPresentation?
    @State private var reviews: ReviewListPresentation?
    @State private var createdRoomID: String?
    let character: RoomCardCharacter
    let availableWidth: CGFloat
    let coversOnly: Bool
    let userID: String?
    let services: AppServices
    let coverAssetName: (String) -> String?
    let characterTransition: AnyTransition

    init(character: RoomCardCharacter, availableWidth: CGFloat, coversOnly: Bool, userID: String?, services: AppServices,
         coverAssetName: @escaping (String) -> String?, characterTransition: AnyTransition = .opacity) {
        self.characterTransition = characterTransition
        self.character = character
        self.availableWidth = availableWidth
        self.coversOnly = coversOnly
        self.userID = userID
        self.services = services
        self.coverAssetName = coverAssetName
        _viewModel = State(initialValue: userID.map {
            BookcaseViewModel(userID: $0, bookService: services.book, userService: services.user)
        } ?? BookcaseViewModel(bookService: services.book))
    }

    private var coverHeight: CGFloat {
        HomeRecommendationLayout.coverHeight(availableWidth: availableWidth, isPhone: AppLayout.isPhone)
    }

    var body: some View {
        Group {
            switch viewModel.loadState {
            case .idle, .loading:
                ProgressView("추천 책 불러오는 중").frame(maxWidth: .infinity, minHeight: coversOnly ? coverHeight : 165)
            case .failed:
                VStack(spacing: 8) {
                    Label("추천 책을 불러오지 못했어요.", systemImage: "wifi.exclamationmark")
                        .font(Font.Pretendard.caption)
                    Button("다시 시도") { Task { await viewModel.retryLoading() } }
                        .frame(minHeight: 44)
                }
                .frame(maxWidth: .infinity)
            case .loaded:
                Group {
                    if coversOnly {
                        coverOnlyRow
                    } else {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 18), count: HomeRecommendationLayout.descriptionColumnCount(availableWidth: availableWidth, isAccessibilitySize: dynamicTypeSize.isAccessibilitySize)), spacing: 24) {
                            ForEach(character.homeContent.recommendations) { recommendation in
                                let book = recommendation.resolve(in: viewModel.books)
                                HomeRecommendationCard(recommendation: recommendation, book: book,
                                                       accentColor: character.homeAccentColor,
                                                       coverAssetName: book.flatMap { coverAssetName($0.id) },
                                                       onSelect: presentDetail)
                            }
                        }
                    }
                }
                .id(character)
                .transition(characterTransition)
            }
        }
        .frame(height: coversOnly ? HomeRecommendationLayout.recommendationHeight(availableWidth: availableWidth,
                                                                                isPhone: AppLayout.isPhone) : nil)
        .clipped()
        .task { await viewModel.refreshWishlist() }
        .authenticationRequiredAlert(isPresented: $showsAuthenticationAlert)
        .fullScreenCover(item: $preview, onDismiss: presentPendingDestination) { book in
            BookPreviewView(book: book, documentService: services.bookDocument)
        }
        .fullScreenCover(item: $reviews) { presentation in
            NavigationStack { BookReviewListView(reviewItems: presentation.reviewItems) }
        }
        .fullScreenCover(item: $creation, onDismiss: {
            if let createdRoomID {
                self.createdRoomID = nil
                openRoom(createdRoomID)
            }
        }) { book in
            if let userID {
                RoomCreationFlowView(userID: userID, services: services, initialBook: book,
                                     bookSelectionPolicy: .locked, onDismiss: { creation = nil }, onEnterRoom: { room in
                    createdRoomID = room.id
                    creation = nil
                })
            }
        }
    }

    /// 작은 화면에서는 제목·설명을 빼고 세 표지만 한 줄에 표시한다.
    private var coverOnlyRow: some View {
        HStack(spacing: 16) {
            ForEach(character.homeContent.recommendations) { recommendation in
                let book = recommendation.resolve(in: viewModel.books)
                Button {
                    if let book { presentDetail(book) }
                } label: {
                    Group {
                        if let book {
                            BookCoverView(book: book, coverAssetName: coverAssetName(book.id), cornerRadius: 12)
                        } else {
                            RoundedRectangle(cornerRadius: 12).fill(Color.surfaceEmphasized)
                                .overlay { Image(systemName: "book.closed").foregroundStyle(Color.textTertiary) }
                        }
                    }
                    .frame(width: BookCoverView.width(forHeight: coverHeight), height: coverHeight)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(book == nil)
                .accessibilityLabel(recommendation.title)
                .accessibilityValue(recommendation.description)
                .accessibilityHint(book == nil ? "책 정보 준비 중" : "책 상세보기")
            }
        }
        .padding(.vertical, 8)
    }

    private struct ReviewListPresentation: Identifiable {
        let bookID: Book.ID
        let reviewItems: [BookDetailViewModel.ReviewItem]
        var id: Book.ID { bookID }
    }

    private func presentDetail(_ book: Book) {
        guard detailOverlay.content == nil else { return }
        let books = character.homeContent.recommendations.compactMap { $0.resolve(in: viewModel.books) }
        let covers = Dictionary(uniqueKeysWithValues: books.compactMap { book in
            coverAssetName(book.id).map { (book.id, $0) }
        })
        detailOverlay.present {
            BookDetailPresentationView(
                books: books, initialBookID: book.id, userID: userID, services: services,
                coverAssetNames: covers,
                isWishlisted: { viewModel.isWishlisted($0) },
                isWishlistUpdating: { viewModel.isUpdatingWishlist($0) },
                onToggleWishlist: { book in
                    guard userID != nil else { showsAuthenticationAlert = true; return }
                    Task { await viewModel.toggleWishlist(for: book) }
                },
                onStartExchangeReading: { book in
                    guard userID != nil else { showsAuthenticationAlert = true; return }
                    pendingCreation = book
                    detailOverlay.dismiss()
                },
                onPreviewBook: { book in
                    pendingPreview = book
                    detailOverlay.dismiss()
                },
                onShowAllReviews: { book, items in
                    guard userID != nil else { showsAuthenticationAlert = true; return }
                    pendingReviews = ReviewListPresentation(bookID: book.id, reviewItems: items)
                    detailOverlay.dismiss()
                },
                onVisibleBookChange: { _ in }, onDismiss: detailOverlay.dismiss
            )
            .overlay(alignment: .bottom) { wishlistFeedback }
        } onDismissCompleted: {
            presentPendingDestination()
        }
    }

    @ViewBuilder private var wishlistFeedback: some View {
        if let feedback = viewModel.feedback {
            Text(feedbackMessage(feedback.kind))
                .font(Font.Pretendard.body)
                .padding(16)
                .background(Color.surfaceEmphasized, in: Capsule())
                .padding(.bottom, 24)
                .task(id: feedback.id) {
                    try? await Task.sleep(for: .seconds(2))
                    guard !Task.isCancelled else { return }
                    viewModel.dismissFeedback(id: feedback.id)
                }
        }
    }

    private func feedbackMessage(_ kind: BookcaseViewModel.Feedback.Kind) -> String {
        switch kind {
        case .wishlistAdded: "위시리스트에 추가되었어요."
        case .wishlistRemoved: "위시리스트에서 삭제되었어요."
        case .wishlistUpdateFailed: "위시리스트를 변경하지 못했어요."
        }
    }

    private func presentPendingDestination() {
        if let pendingPreview { self.pendingPreview = nil; preview = pendingPreview }
        else if let pendingReviews { self.pendingReviews = nil; reviews = pendingReviews }
        else if let pendingCreation { self.pendingCreation = nil; creation = pendingCreation }
    }
}
