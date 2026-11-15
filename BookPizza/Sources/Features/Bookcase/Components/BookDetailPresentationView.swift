//
//  BookDetailPresentationView.swift
//  BookPizza
//

import SwiftUI

/// 수평 책 상세 시트 목록과 드래그 종료 동작을 관리
struct BookDetailPresentationView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let books: [Book]
    let initialBookID: Book.ID
    let userID: AppUser.ID?
    let services: AppServices
    let coverAssetNames: [Book.ID: String]
    let isWishlisted: (Book) -> Bool
    let isWishlistUpdating: (Book) -> Bool
    let showsPreviewAction: Bool
    let onToggleWishlist: (Book) -> Void
    let onStartExchangeReading: (Book) -> Void
    let onPreviewBook: (Book) -> Void
    let onShowAllReviews: (Book, [BookDetailViewModel.ReviewItem]) -> Void
    let onVisibleBookChange: (Book.ID) -> Void
    let onDismiss: () -> Void

    /// 수평 페이징 기준 현재 책 식별자
    @State private var visibleBookID: Book.ID?

    /// 최초 선택 책의 중앙 정렬 완료 여부
    @State private var didApplyInitialPosition = false

    /// 헤더 하향 드래그에 따른 전체 시트 이동 거리
    @State private var dismissalOffset: CGFloat = 0

    /// 책별 상세 ViewModel 보관소
    /// - LazyHStack이 화면 밖 페이지를 해제해도 리뷰를 다시 조회하지 않도록 상세가 열려 있는 동안 유지
    @State private var viewModelStore = BookDetailViewModelStore()

    init(
        books: [Book],
        initialBookID: Book.ID,
        userID: AppUser.ID?,
        services: AppServices,
        coverAssetNames: [Book.ID: String] = [:],
        isWishlisted: @escaping (Book) -> Bool,
        isWishlistUpdating: @escaping (Book) -> Bool,
        showsPreviewAction: Bool = true,
        onToggleWishlist: @escaping (Book) -> Void,
        onStartExchangeReading: @escaping (Book) -> Void,
        onPreviewBook: @escaping (Book) -> Void,
        onShowAllReviews: @escaping (Book, [BookDetailViewModel.ReviewItem]) -> Void,
        onVisibleBookChange: @escaping (Book.ID) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.books = books
        self.initialBookID = initialBookID
        self.userID = userID
        self.services = services
        self.coverAssetNames = coverAssetNames
        self.isWishlisted = isWishlisted
        self.isWishlistUpdating = isWishlistUpdating
        self.showsPreviewAction = showsPreviewAction
        self.onToggleWishlist = onToggleWishlist
        self.onStartExchangeReading = onStartExchangeReading
        self.onPreviewBook = onPreviewBook
        self.onShowAllReviews = onShowAllReviews
        self.onVisibleBookChange = onVisibleBookChange
        self.onDismiss = onDismiss

        _visibleBookID = State(initialValue: initialBookID)
    }

    /// 리뷰 데이터 전달이 필요하지 않은 기존 화면을 위한 호환 생성자
    init(
        books: [Book],
        initialBookID: Book.ID,
        userID: AppUser.ID?,
        services: AppServices,
        coverAssetNames: [Book.ID: String] = [:],
        isWishlisted: @escaping (Book) -> Bool,
        isWishlistUpdating: @escaping (Book) -> Bool,
        showsPreviewAction: Bool = true,
        onToggleWishlist: @escaping (Book) -> Void,
        onStartExchangeReading: @escaping (Book) -> Void,
        onPreviewBook: @escaping (Book) -> Void,
        onShowAllReviews: @escaping (Book) -> Void,
        onVisibleBookChange: @escaping (Book.ID) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.init(
            books: books,
            initialBookID: initialBookID,
            userID: userID,
            services: services,
            coverAssetNames: coverAssetNames,
            isWishlisted: isWishlisted,
            isWishlistUpdating: isWishlistUpdating,
            showsPreviewAction: showsPreviewAction,
            onToggleWishlist: onToggleWishlist,
            onStartExchangeReading: onStartExchangeReading,
            onPreviewBook: onPreviewBook,
            onShowAllReviews: { book, _ in
                onShowAllReviews(book)
            },
            onVisibleBookChange: onVisibleBookChange,
            onDismiss: onDismiss
        )
    }

    var body: some View {
        GeometryReader { proxy in
            presentationContent(in: proxy.size)
        }
        .deferRoomJoinPushNavigation()
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onDismiss)
    }
}

private extension BookDetailPresentationView {

    /// 컨테이너 크기 기준 상세 페이저 구성
    func presentationContent(in containerSize: CGSize) -> some View {
        let calculatedSheetSize: CGSize = sheetSize(in: containerSize)

        let horizontalMargin: CGFloat = max(
            (containerSize.width - calculatedSheetSize.width) / 2,
            0
        )

        return ZStack(alignment: .bottom) {
            detailPager(
                sheetSize: calculatedSheetSize,
                horizontalMargin: horizontalMargin
            )
            .offset(y: max(dismissalOffset, 0))
        }
        // 전체 컨테이너 크기를 기준으로 상세 시트를 하단 정렬
        .frame(
            width: containerSize.width,
            height: containerSize.height,
            alignment: .bottom
        )
    }

    /// 가로·세로 방향 분기 없는 Figma 시트 크기 계산
    func sheetSize(in containerSize: CGSize) -> CGSize {
        let availableWidth = max(
            containerSize.width - AppWindowLayout(width: containerSize.width).horizontalPadding * 2,
            0
        )

        let availableHeight = max(
            containerSize.height - Layout.minimumTopMargin,
            0
        )

        let preferredWidth = containerSize.width * Layout.sheetWidthRatio
        let preferredHeight = containerSize.height * Layout.sheetHeightRatio

        return CGSize(
            width: min(
                availableWidth,
                min(
                    Layout.maximumSheetWidth,
                    max(Layout.minimumSheetWidth, preferredWidth)
                )
            ),
            height: min(
                availableHeight,
                min(
                    Layout.maximumSheetHeight,
                    max(Layout.minimumSheetHeight, preferredHeight)
                )
            )
        )
    }

    /// 인접한 책 상세 시트의 부분 노출과 스냅 이동 구성
    func detailPager(
        sheetSize: CGSize,
        horizontalMargin: CGFloat
    ) -> some View {
        ScrollViewReader { scrollProxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: Layout.pageSpacing) {
                    ForEach(books) { book in
                        detailSheet(
                            for: book,
                            size: sheetSize,
                            isActive: visibleBookID == book.id
                        )
                        .id(book.id)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(
                .horizontal,
                horizontalMargin,
                for: .scrollContent
            )
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(
                .viewAligned(limitBehavior: .always)
            )
            .scrollPosition(id: $visibleBookID, anchor: .center)
            .scrollDisabled(books.count < 2)
            .frame(height: sheetSize.height)
            .defaultScrollAnchor(.center, for: .sizeChanges)
            .task(id: sheetSize) {
                // LazyHStack의 새 시트 너비가 반영된 뒤 현재 책을 다시 중앙에 맞춘다.
                await Task.yield()
                guard !Task.isCancelled else { return }
                alignVisibleBook(with: scrollProxy)
            }
            .onChange(of: visibleBookID) { _, newBookID in
                guard didApplyInitialPosition,
                      let newBookID
                else {
                    return
                }

                onVisibleBookChange(newBookID)
            }
            // 넘기기 전에 양옆 책의 리뷰를 미리 불러와, 시트가 활성화될 때 로딩 없이 바로 보이게 한다
            .task(id: visibleBookID) {
                await preloadAdjacentReviews(around: visibleBookID)
            }
            // 한 책에 잠시 머물면 미리보기에 쓸 EPUB을 미리 받는다 (빠르게 넘기는 중에는 받지 않음)
            .task(id: visibleBookID) {
                try? await Task.sleep(for: .milliseconds(600))
                guard !Task.isCancelled,
                      let book = books.first(where: { $0.id == visibleBookID })
                else {
                    return
                }
                await EPUBPrefetcher.prefetch(book, using: services.bookDocument)
            }
        }
    }

    /// 현재 책 양옆 2권씩 리뷰·작성자를 미리 조회 (가까운 책부터 요청)
    /// - 보관 중인 ViewModel을 쓰므로 이미 불러온 책은 다시 조회하지 않음
    func preloadAdjacentReviews(around bookID: Book.ID?) async {
        guard userID != nil,
              let bookID,
              let index = books.firstIndex(where: { $0.id == bookID })
        else {
            return
        }

        let adjacentViewModels = [index - 1, index + 1, index - 2, index + 2]
            .filter(books.indices.contains)
            .map { detailViewModel(for: books[$0]) }

        await withTaskGroup(of: Void.self) { group in
            for viewModel in adjacentViewModels {
                group.addTask { await viewModel.loadIfNeeded() }
            }
        }
    }

    /// 최초 선택과 창 크기 변경 모두 현재 책을 유지한 채 중앙에 배치한다.
    func alignVisibleBook(with scrollProxy: ScrollViewProxy) {
        let targetID = didApplyInitialPosition ? (visibleBookID ?? initialBookID) : initialBookID

        var transaction = Transaction()
        transaction.disablesAnimations = true

        withTransaction(transaction) {
            scrollProxy.scrollTo(targetID, anchor: .center)
            visibleBookID = targetID
        }

        didApplyInitialPosition = true
    }

    /// 선택 여부에 따른 실제 상세 콘텐츠와 Surface 비활성 레이어 구성
    func detailSheet(
        for book: Book,
        size: CGSize,
        isActive: Bool
    ) -> some View {
        VStack(spacing: 0) {
            modalHeader

            BookDetailView(
                viewModel: detailViewModel(for: book),
                coverAssetName: coverAssetNames[book.id],
                isWishlisted: isWishlisted(book),
                isWishlistUpdating: isWishlistUpdating(book),
                showsPreviewAction: showsPreviewAction,
                onToggleWishlist: {
                    onToggleWishlist(book)
                },
                onStartExchangeReading: {
                    onStartExchangeReading(book)
                },
                onPreviewBook: {
                    onPreviewBook(book)
                },
                onShowAllReviews: { reviewItems in
                    onShowAllReviews(book, reviewItems)
                }
            )
        }
        .frame(width: size.width, height: size.height)
        .background(Color.surfaceCanvas)
        .clipShape(sheetShape)
        .overlay {
            if !isActive {
                Color("color-primitive/common-1000")
                    .opacity(Layout.inactivePageOverlayOpacity)
                    .clipShape(sheetShape)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .allowsHitTesting(isActive)
        .accessibilityHidden(!isActive)
        .reduceMotionAnimation(
            .easeInOut(duration: Layout.pageStateAnimationDuration),
            value: isActive
        )
    }

    /// 인증 여부에 따라 실제 리뷰 서비스 또는 책 정보 전용 Guest ViewModel을 구성합니다.
    /// - 책마다 한 번만 만들고, 다시 그리거나 같은 책으로 돌아오면 보관한 ViewModel을 그대로 사용
    func detailViewModel(for book: Book) -> BookDetailViewModel {
        viewModelStore.viewModel(for: book) {
            guard userID != nil else {
                return BookDetailViewModel(book: book)
            }

            return BookDetailViewModel(
                book: book,
                reviewService: services.review,
                userService: services.user,
                completedReadingCount: nil,
                nicknameCache: viewModelStore.nicknameCache
            )
        }
    }

    /// Figma 시트의 Grabber와 제목 영역
    var modalHeader: some View {
        ZStack {
            Text("책 상세보기")
                .font(Font.Pretendard.headline)
                .foregroundStyle(Color.textPrimary)
        }
        .frame(
            maxWidth: .infinity,
            minHeight: Layout.headerHeight
        )
        .overlay(alignment: .top) {
            Capsule()
                .fill(Color.borderSubtle)
                .frame(
                    width: Layout.grabberWidth,
                    height: Layout.grabberHeight
                )
                .padding(.top, Layout.grabberTopPadding)
                .accessibilityHidden(true)
        }
        .contentShape(.rect)
        .simultaneousGesture(dismissalGesture)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voiceOver("books.details.close", "책 상세보기 닫기"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, onDismiss)
    }

    /// 헤더를 아래로 당겨 상세 화면을 닫는 동작
    var dismissalGesture: some Gesture {
        DragGesture(
            minimumDistance: Layout.minimumDismissDragDistance
        )
        .onChanged { value in
            guard
                value.translation.height > 0,
                abs(value.translation.height) > abs(value.translation.width)
            else {
                return
            }

            dismissalOffset = value.translation.height
        }
        .onEnded { value in
            let shouldDismiss =
                value.translation.height >= Layout.dismissThreshold
                || value.predictedEndTranslation.height
                    >= Layout.predictedDismissThreshold

            if shouldDismiss {
                onDismiss()
            } else {
                withAnimation(reduceMotion ? nil : .snappy) {
                    dismissalOffset = 0
                }
            }
        }
    }

    /// 하단 연결과 상단 둥근 모서리를 표현하는 공통 시트 형태
    var sheetShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: Layout.sheetCornerRadius,
            bottomLeadingRadius: 0,
            bottomTrailingRadius: 0,
            topTrailingRadius: Layout.sheetCornerRadius,
            style: .continuous
        )
    }

    enum Layout {
        static let minimumSheetWidth: CGFloat = 670
        static let maximumSheetWidth: CGFloat = 950

        static let minimumSheetHeight: CGFloat = 700
        static let maximumSheetHeight: CGFloat = 1_030

        static let sheetWidthRatio: CGFloat = 0.8
        static let sheetHeightRatio: CGFloat = 0.85
        static let minimumTopMargin: CGFloat = 64

        static let pageSpacing: CGFloat = 24

        static let inactivePageOverlayOpacity: CGFloat = 0.3
        static let pageStateAnimationDuration: Double = 0.2

        static let sheetCornerRadius: CGFloat = 36
        static let headerHeight: CGFloat = 64

        static let grabberWidth: CGFloat = 60
        static let grabberHeight: CGFloat = 4
        static let grabberTopPadding: CGFloat = 6

        static let minimumDismissDragDistance: CGFloat = 8
        static let dismissThreshold: CGFloat = 100
        static let predictedDismissThreshold: CGFloat = 180
    }
}

#Preview {
    BookDetailPresentationView(
        books: Book.mocks,
        initialBookID: Book.mocks[1].id,
        userID: AppUser.mock.id,
        services: .mock,
        coverAssetNames: Book.mockCoverAssetNames,
        isWishlisted: { _ in false },
        isWishlistUpdating: { _ in false },
        onToggleWishlist: { _ in },
        onStartExchangeReading: { _ in },
        onPreviewBook: { _ in },
        onShowAllReviews: { _ in },
        onVisibleBookChange: { _ in },
        onDismiss: {}
    )
    .background(Color.surfaceCanvas)
}

/// 상세가 열려 있는 동안 책별 상세 ViewModel을 보관
/// - 화면 갱신과 무관한 캐시라 관찰 대상에서 제외한 일반 클래스로 둔다
@MainActor
private final class BookDetailViewModelStore {
    private var viewModels: [Book.ID: BookDetailViewModel] = [:]
    /// 넘겨 보는 책들이 함께 쓰는 리뷰 작성자 닉네임
    let nicknameCache = ReviewerNicknameCache()

    func viewModel(
        for book: Book,
        makeViewModel: () -> BookDetailViewModel
    ) -> BookDetailViewModel {
        if let viewModel = viewModels[book.id] {
            return viewModel
        }

        let viewModel = makeViewModel()
        viewModels[book.id] = viewModel
        return viewModel
    }
}
