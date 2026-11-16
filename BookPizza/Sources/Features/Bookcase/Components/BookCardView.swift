//
//  BookCardView.swift
//  BookPizza
//

import SwiftUI

/// 책 표지, 위시리스트, 제목, 작가를 조합한 책 카드
struct BookCardView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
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

            if presentation.showsSelectionCheck && isSelected {
                selectionCheck
            }
        }
        // 정렬 우선순위가 카드 안에서만 적용되도록 카드를 하나의 묶음으로 만든다
        // (묶지 않으면 우선순위가 화면 전체 기준이 되어 다른 카드의 하트보다도 앞서게 된다)
        .accessibilityElement(children: .contain)
        .padding(.top, compactWidth == nil ? presentation.contentTopInset : compactSelectionInset)
        .padding(.bottom, compactWidth == nil ? 0 : compactSelectionInset)
        // 높이는 최소값만 정한다: 기본 글자 크기에서는 카드 높이 그대로, 글자가 커지면 제목·작가만큼 늘어나
        // 아래 줄 카드 표지와 겹치지 않는다
        .frame(width: cardWidth, alignment: .top)
        .frame(minHeight: compactWidth == nil ? presentation.cardHeight : nil, alignment: .top)
        .background {
            RoundedRectangle(cornerRadius: Layout.selectionCornerRadius)
                .fill(
                    isSelected
                        ? Color.selectionBookBackgroundSelected
                        : Color.clear
                )
        }
    }

    /// 선택한 책 표지 오른쪽 위에 두는 선택 표시
    /// - 선택 배경색만으로는 색을 구별하기 어려운 사용자가 알 수 없어서, 도형(체크 아이콘)으로도 알린다
    /// - 채운 원과 흰 체크로 표시한다. 선택 상태는 카드가 읽으므로 VoiceOver에서는 숨긴다
    private var selectionCheck: some View {
        Image(systemName: "checkmark.circle.fill")
            .symbolRenderingMode(.palette)
            .resizable()
            .scaledToFit()
            .foregroundStyle(Color.white, Color.actionPrimaryBackground)
            .frame(width: Layout.selectionCheckSize, height: Layout.selectionCheckSize)
            .padding(.trailing, (cardWidth - coverWidth) / 2 + Layout.selectionCheckInset)
            .padding(.top, Layout.selectionCheckInset)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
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
            coverAssetName: coverAssetName
        )
        .frame(width: coverWidth, height: BookCoverView.height(forWidth: coverWidth))
        .accessibilityHidden(true)
    }

    /// 44×44pt 터치 영역 위시리스트 버튼
    private var wishlistButton: some View {
        Button(action: onToggleWishlist) {
            Image(isWishlisted ? "heart-fill" : "heart")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(colorScheme == .dark ? Color.white : Color.accentColor)
                .frame(width: Layout.heartIconWidth, height: Layout.heartIconHeight)
                .frame(width: Layout.heartVisualSize, height: Layout.heartVisualSize)
                .background(Color.surfaceEmphasized, in: .circle)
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

    /// 제목·작가 줄 수: 기본 한 줄, 접근성 글자 크기에서는 두 줄까지 (카드 폭이 좁아 한 줄이면 거의 다 잘림)
    private var informationLineLimit: Int { dynamicTypeSize.isAccessibilitySize ? 2 : 1 }

    /// 책 제목과 작가 정보
    private var bookInformation: some View {
        VStack(spacing: Layout.informationSpacing) {
            Text(book.title)
                .font(Font.Pretendard.bookTitle)
                .foregroundStyle(Color.textPrimary)
                .lineLimit(informationLineLimit)

            Text(book.author)
                .font(Font.Pretendard.caption3)
                .foregroundStyle(Color.textSecondary)
                .lineLimit(informationLineLimit)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        // 좁은 화면에서는 제목·작가도 표지와 같은 좌우 여백 안에 두어 선택 배경 끝에 붙지 않게 한다
        .padding(.horizontal, compactWidth != nil && compactSelectionInset > 0 ? (cardWidth - coverWidth) / 2 : 0)
    }
}

private extension BookCardView {
    enum Layout {
        static let selectionCornerRadius: CGFloat = 16
        static let compactSelectionInset: CGFloat = 6
        static let selectionCheckSize: CGFloat = 24
        /// 표지 오른쪽 위 모서리에서 안쪽으로 들인 거리
        static let selectionCheckInset: CGFloat = 6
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
        // 표지 양옆에 12씩 선택 배경 여백을 둔다
        case .roomSelection: coverWidth + 24
        case .homeRecommendation: coverWidth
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

    /// 표지 세로 길이는 유지하고, 가로는 공통 표지 비율(2:3)로 계산한다
    var coverHeight: CGFloat {
        switch self {
        case .bookcase, .wishlist: 218
        case .roomSelection, .homeRecommendation: 160
        }
    }

    var coverWidth: CGFloat {
        BookCoverView.width(forHeight: coverHeight)
    }

    /// 하트(위시리스트) 버튼 노출 여부 (방 선택에서는 숨김)
    var showsWishlistButton: Bool {
        self != .roomSelection && self != .homeRecommendation
    }

    /// 선택 배경과 표지 사이 위쪽 여백 (선택 배경이 없는 위시리스트는 0)
    /// 선택했을 때 표지 위에 체크 아이콘을 보여줄지 (방 만들기 책 고르기에서만)
    var showsSelectionCheck: Bool {
        self == .roomSelection
    }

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

extension BookCardView {
    /// 방 만들기 책 그리드 열 너비 기준 (방 선택 카드 너비)
    static var roomSelectionWidth: CGFloat { Presentation.roomSelection.cardWidth }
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
