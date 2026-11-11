//
//  BookCardView.swift
//  BookPizza
//

import SwiftUI

/// 책 표지, 위시리스트, 제목, 작가를 조합한 책 카드
struct BookCardView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    /// 사용하는 화면에 따른 카드 규격과 부가 기능 구성
    enum Presentation: Equatable {
        case bookcase
        case roomSelection
        /// 로그인 전 홈의 공개 책 추천 목록
        case homeRecommendation
        /// 마이페이지 위시리스트 (책장과 같은 크기 + 하트, 선택 배경 없음)
        case wishlist
    }

    /// 적응형 그리드에서 사용하는 카드 기준 너비
    static var preferredWidth: CGFloat { Presentation.bookcase.cardWidth }

    /// 위시리스트 카드 높이 (마이페이지 가로 스크롤처럼 바깥에서 높이를 고정해야 할 때 사용)
    static var wishlistHeight: CGFloat {
        Presentation.wishlist.cardHeight
    }

    let book: Book
    private let coverAssetName: String?
    private let compactWidth: CGFloat?
    let isSelected: Bool
    let isWishlisted: Bool
    let isWishlistUpdating: Bool
    private let requiresWishlistLogin: Bool
    private let presentation: Presentation
    let onSelect: () -> Void
    let onToggleWishlist: () -> Void

    /// 선택 상태를 외부에서 주입받는 재사용형 카드 구성
    init(
        book: Book,
        coverAssetName: String? = nil,
        isSelected: Bool = false,
        compactWidth: CGFloat? = nil,
        isWishlisted: Bool = false,
        isWishlistUpdating: Bool = false,
        requiresWishlistLogin: Bool = false,
        presentation: Presentation = .bookcase,
        onSelect: @escaping () -> Void,
        onToggleWishlist: @escaping () -> Void = {}
    ) {
        self.book = book
        self.coverAssetName = coverAssetName
        self.compactWidth = compactWidth
        self.isSelected = isSelected
        self.isWishlisted = isWishlisted
        self.isWishlistUpdating = isWishlistUpdating
        self.requiresWishlistLogin = requiresWishlistLogin
        self.presentation = presentation
        self.onSelect = onSelect
        self.onToggleWishlist = onToggleWishlist
    }

    private var cardWidth: CGFloat { compactWidth ?? presentation.cardWidth }
    private var coverWidth: CGFloat { compactWidth.map { max(1, $0 - 8) } ?? presentation.coverWidth }
    private var coverAspectRatio: CGFloat { presentation.coverAspectRatio }
    /// 좁은 화면 카드에서 선택 배경이 표지·제목에 붙지 않도록 위아래에 둘 여백 (좌우 여백 4와 맞춤)
    /// - 선택 배경이 없는 위시리스트·추천 카드는 여백 없이 그대로 둔다
    private var compactSelectionInset: CGFloat {
        presentation.contentTopInset > 0 ? Layout.compactSelectionInset : 0
    }

    var body: some View {
        if presentation.showsWishlistButton {
            card.accessibilityElement(children: .contain)
        } else {
            card
        }
    }

    private var card: some View {
        ZStack(alignment: .topTrailing) {
            selectionButton
                .accessibilitySortPriority(presentation.showsWishlistButton ? 1 : 0)

            if presentation.showsWishlistButton {
                wishlistButton
                    .padding(.trailing, (cardWidth - coverWidth) / 2)
            }
        }
        // 정렬 우선순위가 카드 안에서만 적용되도록 카드를 하나의 묶음으로 만든다
        // (묶지 않으면 우선순위가 화면 전체 기준이 되어 다른 카드의 하트보다도 앞서게 된다)
        .accessibilityElement(children: .contain)
        .padding(.top, compactWidth == nil ? presentation.contentTopInset : compactSelectionInset)
        .padding(.bottom, compactWidth == nil ? 0 : compactSelectionInset)
        .frame(
            width: cardWidth,
            height: compactWidth == nil ? presentation.cardHeight : nil,
            alignment: .top
        )
        .background {
            RoundedRectangle(cornerRadius: Layout.selectionCornerRadius)
                .fill(
                    isSelected
                        ? Color.selectionBookBackgroundSelected
                        : Color.clear
                )
        }
    }

    /// 책 상세 화면 이동용 카드 선택 영역
    private var selectionButton: some View {
        Button(action: onSelect) {
            VStack(spacing: Layout.contentSpacing) {
                coverImage

                bookInformation
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(book.title), \(book.author)")
        .accessibilityHint(presentation.accessibilityHint(using: voiceOver))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Asset, 원격 이미지, 메타데이터 기본 표지의 공통 표시 영역
    private var coverImage: some View {
        BookCoverView(
            book: book,
            coverAssetName: coverAssetName,
            cornerRadius: Layout.coverCornerRadius,
            aspectRatio: coverAspectRatio
        )
        .frame(
            width: coverWidth,
            height: BookCoverView.height(forWidth: coverWidth, aspectRatio: coverAspectRatio)
        )
        .accessibilityHidden(true)
    }

    /// 44×44pt 터치 영역 위시리스트 버튼
    private var wishlistButton: some View {
        Button(action: onToggleWishlist) {
            Image(isWishlisted ? "heart-fill" : "heart")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(.accent)
                .frame(width: Layout.heartIconWidth, height: Layout.heartIconHeight)
                .frame(width: Layout.heartVisualSize, height: Layout.heartVisualSize)
                .background(Color.surfaceCanvas, in: .circle)
                .accessibilityHidden(true)
        }
        .buttonStyle(.plain)
        .frame(width: Layout.minimumHitArea, height: Layout.minimumHitArea)
        .contentShape(.rect)
        .disabled(isWishlistUpdating)
        .accessibilityLabel(wishlistAccessibilityLabel)
        .accessibilityValue(requiresWishlistLogin ? "" : wishlistAccessibilityValue)
    }

    private var wishlistAccessibilityLabel: String {
        if requiresWishlistLogin { return voiceOver("books.wishlist.guest", "로그인 후 위시리스트에 추가") }
        return isWishlisted
            ? voiceOver("books.wishlist.remove", "위시리스트에서 제거")
            : voiceOver("books.wishlist.add", "위시리스트에 추가")
    }

    private var wishlistAccessibilityValue: String {
        isWishlisted
            ? voiceOver("books.wishlist.added", "담김")
            : voiceOver("books.wishlist.notAdded", "담기지 않음")
    }

    /// 책 제목과 작가 정보
    private var bookInformation: some View {
        VStack(spacing: Layout.informationSpacing) {
            Text(book.title)
                .font(Font.Pretendard.bookTitle)
                .foregroundStyle(Color.textPrimary)
                .lineLimit(1)

            Text(book.author)
                .font(Font.Pretendard.caption3)
                .foregroundStyle(Color.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        // 좁은 화면에서는 제목·작가도 표지와 같은 좌우 여백 안에 두어 선택 배경 끝에 붙지 않게 한다
        .padding(.horizontal, compactWidth != nil && compactSelectionInset > 0 ? (cardWidth - coverWidth) / 2 : 0)
    }
}

private extension BookCardView {
    enum Layout {
        static let coverCornerRadius: CGFloat = 8
        static let selectionCornerRadius: CGFloat = 16
        static let compactSelectionInset: CGFloat = 6
        static let contentSpacing: CGFloat = 12
        static let informationSpacing: CGFloat = 2
        static let minimumHitArea: CGFloat = 44
        static let heartVisualSize: CGFloat = 28
        static let heartIconWidth: CGFloat = 16
        static let heartIconHeight: CGFloat = 16
    }
}

private extension BookCardView.Presentation {
    var cardWidth: CGFloat {
        switch self {
        // 표지 양옆에 13.5씩 선택 배경 여백을 둔다
        case .bookcase, .wishlist: coverWidth + 27
        case .roomSelection: 112
        case .homeRecommendation: 88
        }
    }

    var cardHeight: CGFloat {
        switch self {
        case .bookcase: 278
        case .roomSelection: 221
        case .homeRecommendation: 201
        // 책장 카드(278)에서 선택 배경용 위 여백(contentTopInset 10)을 뺀 높이
        case .wishlist: 268
        }
    }

    var coverWidth: CGFloat {
        switch self {
        // 기존 표지 높이(218)는 유지하고 3:4 비율에 맞춰 가로를 늘린다
        case .bookcase, .wishlist: BookCoverView.width(forHeight: 218, aspectRatio: coverAspectRatio)
        case .roomSelection, .homeRecommendation: 88
        }
    }

    /// 책장·위시리스트는 3:4, 나머지는 공통 표지 비율 사용
    var coverAspectRatio: CGFloat {
        switch self {
        case .bookcase, .wishlist: BookCoverView.bookcaseAspectRatio
        case .roomSelection, .homeRecommendation: BookCoverView.aspectRatio
        }
    }

    /// 하트(위시리스트) 버튼 노출 여부 (방 선택에서는 숨김)
    var showsWishlistButton: Bool {
        self != .roomSelection && self != .homeRecommendation
    }

    /// 선택 배경과 표지 사이 위쪽 여백 (선택 배경이 없는 위시리스트는 0)
    var contentTopInset: CGFloat {
        switch self {
        case .wishlist, .homeRecommendation: 0
        case .bookcase, .roomSelection: 10
        }
    }

    func accessibilityHint(using voiceOver: VoiceOverLocalization) -> String {
        switch self {
        case .bookcase, .wishlist: voiceOver("books.card.details", "책 상세 보기")
        case .roomSelection: voiceOver("creation.books.cardHint", "교환독서 책 선택")
        case .homeRecommendation: voiceOver("books.card.bookshelf", "책장으로 이동")
        }
    }
}

#Preview("Bookcase") {
    @Previewable @State var isSelected = false

    BookCardView(
        book: .mock,
        isSelected: isSelected,
        isWishlisted: false,
        isWishlistUpdating: false,
        onSelect: { isSelected.toggle() },
        onToggleWishlist: {}
    )
}

#Preview("Room Selection") {
    @Previewable @State var isSelected = false

    BookCardView(
        book: .mock,
        coverAssetName: Book.mockCoverAssetNames[Book.mock.id],
        isSelected: isSelected,
        presentation: .roomSelection,
        onSelect: { isSelected.toggle() }
    )
    .padding(32)
    .background(Color.surfaceCanvas)
}

#Preview("Wishlist") {
    BookCardView(
        book: .mock,
        coverAssetName: Book.mockCoverAssetNames[Book.mock.id],
        isWishlisted: true,
        presentation: .wishlist,
        onSelect: {}
    )
    .padding(32)
    .background(Color.surfaceCanvas)
}
