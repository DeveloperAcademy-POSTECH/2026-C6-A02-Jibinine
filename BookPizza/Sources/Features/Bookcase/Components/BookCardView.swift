//
//  BookCardView.swift
//  BookPizza
//

import SwiftUI

/// 책 표지, 위시리스트, 제목, 작가를 조합한 책 카드
struct BookCardView: View {
    /// 사용하는 화면에 따른 카드 규격과 부가 기능 구성
    enum Presentation: Equatable {
        case bookcase
        case roomSelection
    }

    /// 적응형 그리드에서 사용하는 카드 기준 너비
    static let preferredWidth: CGFloat = 147

    let book: Book
    private let coverAssetName: String?
    let isSelected: Bool
    let isWishlisted: Bool
    let isWishlistUpdating: Bool
    private let presentation: Presentation
    let onSelect: () -> Void
    let onToggleWishlist: () -> Void

    /// 선택 상태를 외부에서 주입받는 재사용형 카드 구성
    init(
        book: Book,
        coverAssetName: String? = nil,
        isSelected: Bool = false,
        isWishlisted: Bool = false,
        isWishlistUpdating: Bool = false,
        presentation: Presentation = .bookcase,
        onSelect: @escaping () -> Void,
        onToggleWishlist: @escaping () -> Void = {}
    ) {
        self.book = book
        self.coverAssetName = coverAssetName
        self.isSelected = isSelected
        self.isWishlisted = isWishlisted
        self.isWishlistUpdating = isWishlistUpdating
        self.presentation = presentation
        self.onSelect = onSelect
        self.onToggleWishlist = onToggleWishlist
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            selectionButton

            if presentation == .bookcase {
                wishlistButton
                    .padding(.trailing, Layout.coverHorizontalInset)
            }
        }
        .padding(.top, Layout.contentTopInset)
        .frame(
            width: presentation.cardWidth,
            height: presentation.cardHeight,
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
        .accessibilityHint(presentation.accessibilityHint)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// 로컬 에셋 또는 Book 모델의 원격 URL 표지
    private var coverImage: some View {
        Group {
            if let coverAssetName {
                Image(coverAssetName)
                    .resizable()
                    .scaledToFill()
            } else if let coverURL {
                AsyncImage(url: coverURL) { phase in
                    if let image = phase.image {
                        image
                            .resizable()
                            .scaledToFill()
                    } else if phase.error != nil {
                        coverPlaceholder
                    } else {
                        coverLoadingPlaceholder
                    }
                }
            } else {
                coverPlaceholder
            }
        }
        .frame(width: presentation.coverWidth, height: presentation.coverHeight)
        .clipShape(.rect(cornerRadius: Layout.coverCornerRadius))
        .accessibilityHidden(true)
    }

    /// Firebase Storage 다운로드 URL 검증
    private var coverURL: URL? {
        guard
            let rawURL = book.coverImageURL?.trimmingCharacters(in: .whitespacesAndNewlines),
            !rawURL.isEmpty,
            let url = URL(string: rawURL),
            let scheme = url.scheme?.lowercased(),
            scheme == "https" || scheme == "http"
        else {
            return nil
        }

        return url
    }

    /// 표지 URL 없음 또는 다운로드 실패 상태
    private var coverPlaceholder: some View {
        Color(.secondarySystemBackground)
    }

    /// 원격 표지 다운로드 진행 상태
    private var coverLoadingPlaceholder: some View {
        ZStack {
            Color(.secondarySystemBackground)
            ProgressView()
        }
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
        }
        .buttonStyle(.plain)
        .frame(width: Layout.minimumHitArea, height: Layout.minimumHitArea)
        .contentShape(.rect)
        .disabled(isWishlistUpdating)
        .accessibilityLabel(isWishlisted ? "위시리스트에서 제거" : "위시리스트에 추가")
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
    }
}

private extension BookCardView {
    enum Layout {
        static let coverCornerRadius: CGFloat = 8
        static let coverHorizontalInset: CGFloat = 13.5
        static let contentTopInset: CGFloat = 10
        static let selectionCornerRadius: CGFloat = 16
        static let contentSpacing: CGFloat = 12
        static let informationSpacing: CGFloat = 2
        static let minimumHitArea: CGFloat = 44
        static let heartVisualSize: CGFloat = 28
        static let heartIconWidth: CGFloat = 14
        static let heartIconHeight: CGFloat = 13
    }
}

private extension BookCardView.Presentation {
    var cardWidth: CGFloat {
        switch self {
        case .bookcase: BookCardView.preferredWidth
        case .roomSelection: 112
        }
    }

    var cardHeight: CGFloat {
        switch self {
        case .bookcase: 278
        case .roomSelection: 221
        }
    }

    var coverWidth: CGFloat {
        switch self {
        case .bookcase: 120
        case .roomSelection: 88
        }
    }

    var coverHeight: CGFloat {
        switch self {
        case .bookcase: 218
        case .roomSelection: 160
        }
    }

    var accessibilityHint: String {
        switch self {
        case .bookcase: "책 상세 보기"
        case .roomSelection: "교환독서 책 선택"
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
