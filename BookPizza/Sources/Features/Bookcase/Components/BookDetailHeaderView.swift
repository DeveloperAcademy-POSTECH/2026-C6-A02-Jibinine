//
//  BookDetailHeaderView.swift
//  BookPizza
//

import SwiftUI

/// 책 상세 상단 정보와 주요 동작 구성
struct BookDetailHeaderView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var usesCompactLayout: Bool { windowLayout.usesCompactLayout }
    /// 접근성 글자 크기(AX1~AX5): 버튼을 세로로 쌓고, 제목 줄 수 제한을 푼다
    private var isLarge: Bool { dynamicTypeSize.isAccessibilitySize }
    /// 하트 아이콘: 기본 24, 버튼 글자(headline)와 같은 비율로 커진다
    /// (버튼은 아이콘 + 위아래·좌우 여백 14라서 기본 크기에서 52×52 그대로)
    @ScaledMetric(relativeTo: .headline) private var actionIconSize: CGFloat = Layout.actionIconSize
    /// 완독 피자 아이콘·서지 정보 구분선 높이: 본문 글자와 같이 커진다
    @ScaledMetric(relativeTo: .body) private var summaryIconSize: CGFloat = Layout.summaryIconSize
    @ScaledMetric(relativeTo: .body) private var metadataDividerHeight: CGFloat = Layout.metadataDividerHeight
    /// 표지는 세로 길이를 기준으로 두고, 가로는 공통 표지 비율로 계산한다
    private var coverHeight: CGFloat { usesCompactLayout ? 109 : 231 }
    private var coverWidth: CGFloat { BookCoverView.width(forHeight: coverHeight) }
    private var actionSpacing: CGFloat { usesCompactLayout ? 8 : 12 }
    let book: Book
    private let coverAssetName: String?
    let averageRating: Double?
    let reviewCount: Int
    let completedReadingCount: Int?
    let isGuest: Bool
    let isWishlisted: Bool
    let isWishlistUpdating: Bool
    let showsPreviewAction: Bool
    let onToggleWishlist: () -> Void
    let onStartExchangeReading: () -> Void
    let onPreviewBook: () -> Void

    /// Preview 에셋과 실제 표지 URL을 분리한 입력 구성
    init(
        book: Book,
        coverAssetName: String? = nil,
        averageRating: Double?,
        reviewCount: Int,
        completedReadingCount: Int?,
        isGuest: Bool,
        isWishlisted: Bool,
        isWishlistUpdating: Bool,
        showsPreviewAction: Bool = true,
        onToggleWishlist: @escaping () -> Void,
        onStartExchangeReading: @escaping () -> Void,
        onPreviewBook: @escaping () -> Void
    ) {
        self.book = book
        self.coverAssetName = coverAssetName
        self.averageRating = averageRating
        self.reviewCount = reviewCount
        self.completedReadingCount = completedReadingCount
        self.isGuest = isGuest
        self.isWishlisted = isWishlisted
        self.isWishlistUpdating = isWishlistUpdating
        self.showsPreviewAction = showsPreviewAction
        self.onToggleWishlist = onToggleWishlist
        self.onStartExchangeReading = onStartExchangeReading
        self.onPreviewBook = onPreviewBook
    }

    var body: some View {
        if usesCompactLayout {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top, spacing: 16) {
                    coverImage
                    bookInformation
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                actionButtons
            }
        } else {
            tabletContent
        }
    }

    @ViewBuilder
    private var tabletContent: some View {
        if isLarge {
            // 접근성 글자 크기: 표지 옆 칸은 좁아서, 버튼은 표지·정보 아래에 전체 폭으로 둔다
            VStack(alignment: .leading, spacing: Layout.contentSpacing) {
                HStack(alignment: .top, spacing: Layout.contentSpacing) {
                    coverImage
                    bookInformation
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                actionButtons
            }
        } else {
            regularTabletContent
        }
    }

    private var regularTabletContent: some View {
        HStack(alignment: .top, spacing: Layout.contentSpacing) {
            coverImage

            VStack(alignment: .leading, spacing: 0) {
                bookInformation

                Spacer(minLength: Layout.minimumInformationSpacing)

                actionButtons
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, minHeight: coverHeight, alignment: .leading)
    }
}

private extension BookDetailHeaderView {
    /// Asset, 원격 이미지, 메타데이터 기본 표지의 공통 표시 영역
    var coverImage: some View {
        BookCoverView(
            book: book,
            coverAssetName: coverAssetName
        )
        .frame(width: coverWidth, height: coverHeight)
        .accessibilityHidden(true)
    }

    /// 책 제목과 서지·평가 정보
    var bookInformation: some View {
        VStack(alignment: .leading, spacing: Layout.informationSpacing) {
            VStack(alignment: .leading, spacing: Layout.titleSpacing) {
                Text(book.title)
                    .font(usesCompactLayout ? Font.Pretendard.title2 : Font.Pretendard.title)
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(isLarge ? nil : 2)
                    .accessibilityAddTraits(.isHeader)

                metadata
            }

            ratingSummary

            if let completedReadingCount {
                completedReadingSummary(count: completedReadingCount)
            }
        }
    }

    /// 가로 공간에 따른 서지 정보 재배치
    @ViewBuilder
    var metadata: some View {
        if usesCompactLayout {
            VStack(alignment: .leading, spacing: 4) {
                primaryMetadataText
                secondaryMetadataText
            }
            .font(Font.Pretendard.caption2)
            .foregroundStyle(Color.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
        } else {
            tabletMetadata
        }
    }

    var tabletMetadata: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Layout.metadataSpacing) {
                primaryMetadataText
                    .lineLimit(1)

                Rectangle()
                    .fill(Color.borderSubtle)
                    .frame(width: 1, height: metadataDividerHeight)
                    .accessibilityHidden(true)

                secondaryMetadataText
                    .lineLimit(1)
            }

            VStack(alignment: .leading, spacing: Layout.compactMetadataSpacing) {
                primaryMetadataText
                secondaryMetadataText
            }
        }
        .font(Font.Pretendard.body)
        .foregroundStyle(Color.textPrimary)
    }

    /// 0.5점 단위 별점과 리뷰 요약
    var ratingSummary: some View {
        Group {
            if usesCompactLayout {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Layout.ratingContentSpacing) {
                        ratingStars
                        ratingText
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        ratingStars
                        ratingText
                    }
                }
            } else {
                HStack(spacing: Layout.ratingContentSpacing) {
                    StarRatingView(rating: averageRating)
                    Text(ratingDescription)
                        .font(Font.Pretendard.caption)
                        .foregroundStyle(Color.textSecondary)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voiceOver("books.rating.average", "평균 별점"))
        .accessibilityValue(ratingAccessibilityValue)
    }

    var ratingStars: some View {
        StarRatingView(rating: averageRating, starSize: usesCompactLayout ? 14 : 20)
    }

    var ratingText: some View {
        Text(ratingDescription)
            .font(usesCompactLayout ? Font.Pretendard.caption3 : Font.Pretendard.caption)
            .foregroundStyle(Color.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// 완독 인원 집계 안내
    func completedReadingSummary(count: Int) -> some View {
        let formattedCount = count.formatted(.number.locale(voiceOver.locale))
        return Label {
            Text("\(count.formatted())판의 피자가 완성된 책이에요.")
                .font(usesCompactLayout ? Font.Pretendard.caption3 : Font.Pretendard.caption)
        } icon: {
            Image("pizza")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: summaryIconSize, height: summaryIconSize)
                .accessibilityHidden(true)
        }
        .foregroundStyle(Color.textAccent)
        .accessibilityLabel(voiceOver("books.details.completedGroups", "\(formattedCount)판의 피자가 완성된 책이에요."))
    }

    /// 위시리스트와 교환독서 시작 동작
    /// - 기본: [하트][교환독서 시작하기][책 미리보기] 한 줄
    /// - 접근성 글자 크기: [하트][교환독서 시작하기] / [책 미리보기] 두 줄 (한 줄이면 버튼 글자가 여러 줄로 깨짐)
    @ViewBuilder
    var actionButtons: some View {
        if isLarge {
            VStack(alignment: .leading, spacing: actionSpacing) {
                HStack(spacing: actionSpacing) {
                    wishlistButton
                    mainActionButton
                }
                if showsSecondaryPreview {
                    previewButton
                }
            }
        } else {
            HStack(spacing: actionSpacing) {
                wishlistButton
                mainActionButton
                if showsSecondaryPreview {
                    previewButton
                }
            }
        }
    }

    /// 로그인했고 미리보기가 있으면, 교환독서 시작 옆에 보조 버튼으로 "책 미리보기"를 둔다
    /// (게스트는 "책 미리보기"가 메인 버튼이라 따로 두지 않는다)
    var showsSecondaryPreview: Bool { !isGuest && showsPreviewAction }

    var wishlistButton: some View {
        Button(action: onToggleWishlist) {
            Image(isWishlisted ? "heart-fill" : "heart")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(colorScheme == .dark ? Color.white : Color.iconAccent)
                .frame(width: actionIconSize, height: actionIconSize)
                .padding(Layout.actionIconPadding)
                .frame(minWidth: Layout.actionHeight, minHeight: Layout.actionHeight)
                .background(Color.surfaceEmphasized, in: .rect(cornerRadius: Layout.actionCornerRadius))
                .accessibilityHidden(true)
        }
        .buttonStyle(.plain)
        .disabled(isWishlistUpdating)
        .accessibilityLabel(isGuest
            ? voiceOver("books.wishlist.guest", "로그인 후 위시리스트에 추가")
            : voiceOver("books.wishlist.title", "위시리스트"))
        .accessibilityValue(wishlistAccessibilityValue)
    }

    @ViewBuilder
    var mainActionButton: some View {
        if isGuest, showsPreviewAction {
            primaryActionButton(title: "책 미리보기", action: onPreviewBook)
                .accessibilityLabel(previewAccessibilityLabel)
        } else {
            primaryActionButton(title: "교환독서 시작하기", action: onStartExchangeReading)
                .accessibilityLabel(voiceOver("books.details.startReading", "교환독서 시작하기"))
        }
    }

    var previewButton: some View {
        Button(action: onPreviewBook) {
            Text("책 미리보기")
                .font(usesCompactLayout ? Font.Pretendard.bodySmall : Font.Pretendard.headline)
                .multilineTextAlignment(.center)
                .padding(.horizontal, usesCompactLayout ? 4 : 0)
                .padding(.vertical, ButtonLayout.verticalPadding)
                .foregroundStyle(Color.textAccent)
                .frame(maxWidth: .infinity, minHeight: Layout.actionHeight)
                .background(Color.surfaceEmphasized, in: .rect(cornerRadius: Layout.actionCornerRadius))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(previewAccessibilityLabel)
    }

    func primaryActionButton(title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(usesCompactLayout ? Font.Pretendard.bodySmall : Font.Pretendard.headline)
                .multilineTextAlignment(.center)
                .padding(.horizontal, usesCompactLayout ? 4 : 0)
                // 기본 크기에서는 높이 52 그대로, 글자가 커지면 늘어난다 (공통 버튼과 같은 여백)
                .padding(.vertical, ButtonLayout.verticalPadding)
                .foregroundStyle(Color.textOnAccent)
                .frame(maxWidth: .infinity, minHeight: Layout.actionHeight)
                .background(
                    Color.actionPrimaryBackground,
                    in: .rect(cornerRadius: Layout.actionCornerRadius)
                )
        }
        .buttonStyle(.plain)
    }

    var wishlistAccessibilityValue: String {
        guard !isGuest else { return "" }
        return isWishlisted
            ? voiceOver("books.wishlist.added", "담김")
            : voiceOver("books.wishlist.notAdded", "담기지 않음")
    }

    var previewAccessibilityLabel: String {
        let pageLimit = ReadingPageSequence.previewPageLimit.formatted(.number.locale(voiceOver.locale))
        return voiceOver("books.details.preview", "최대 \(pageLimit)쪽까지 미리보기")
    }

    var primaryMetadataText: some View {
        Text(book.bibliographicSubtitle)
            .accessibilityLabel(bibliographicAccessibilityLabel)
    }

    var bibliographicAccessibilityLabel: String {
        let author = voiceOver("books.details.author", "\(book.author) 지음")
        let publisher = book.publisher?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let year = book.publishedYear.flatMap { $0 > 0 ? String($0) : nil }

        switch (publisher.isEmpty, year) {
        case (false, let year?):
            return author + ". " + voiceOver("books.details.publishedByIn", "\(publisher), \(year)년 출판")
        case (false, nil):
            return author + ". " + voiceOver("books.details.publishedBy", "\(publisher) 출판")
        case (true, let year?):
            return author + ". " + voiceOver("books.details.publishedIn", "\(year)년 출판")
        case (true, nil):
            return author
        }
    }

    var secondaryMetadataText: some View {
        Text(secondaryMetadata)
            .accessibilityLabel(secondaryMetadataAccessibilityLabel)
    }

    var secondaryMetadataAccessibilityLabel: String {
        guard let pageCount = book.pageCount, pageCount > 0 else { return book.genre }
        let formattedCount = pageCount.formatted(.number.locale(voiceOver.locale))
        return voiceOver("books.details.genreAndPages", "\(book.genre) · \(formattedCount)쪽")
    }

    var secondaryMetadata: String {
        guard let pageCount = book.pageCount, pageCount > 0 else {
            return book.genre
        }

        return String(localized: "\(book.genre) · \(pageCount)쪽")
    }

    var ratingDescription: String {
        guard let formattedAverageRating else {
            return String(localized: "평가 없음 (\(reviewCount.formatted())개의 리뷰)")
        }

        return String(localized: "\(formattedAverageRating) (\(reviewCount.formatted())개의 리뷰)")
    }

    var formattedAverageRating: String? {
        averageRating?.formatted(.number.precision(.fractionLength(1)))
    }

    var ratingAccessibilityValue: String {
        if isGuest { return voiceOver("books.rating.guest", "로그인 후 확인할 수 있어요.") }
        guard let averageRating else { return voiceOver("books.rating.none", "표시할 별점 없음") }
        let rating = averageRating.formatted(.number.precision(.fractionLength(1)).locale(voiceOver.locale))
        let count = reviewCount.formatted(.number.locale(voiceOver.locale))
        return voiceOver("books.rating.averageValue", "\(rating)점, 리뷰 \(count)개")
    }
}

private extension BookDetailHeaderView {
    enum Layout {
        static let contentSpacing: CGFloat = 20
        static let minimumInformationSpacing: CGFloat = 16
        static let informationSpacing: CGFloat = 12
        static let titleSpacing: CGFloat = 8
        static let metadataSpacing: CGFloat = 8
        static let compactMetadataSpacing: CGFloat = 4
        static let metadataDividerHeight: CGFloat = 19
        static let ratingContentSpacing: CGFloat = 8
        static let summaryIconSize: CGFloat = 20
        static let actionHeight: CGFloat = 52
        static let actionIconSize: CGFloat = 24
        /// 하트 아이콘 둘레 여백 ((52 - 24) / 2)
        static let actionIconPadding: CGFloat = 14
        static let actionCornerRadius: CGFloat = 16
    }
}

#Preview {
    @Previewable @State var isWishlisted = false

    BookDetailHeaderView(
        book: .mock,
        coverAssetName: Book.mockCoverAssetNames[Book.mock.id],
        averageRating: 4.3,
        reviewCount: 1_000,
        completedReadingCount: 500,
        isGuest: false,
        isWishlisted: isWishlisted,
        isWishlistUpdating: false,
        onToggleWishlist: { isWishlisted.toggle() },
        onStartExchangeReading: {},
        onPreviewBook: {}
    )
    .padding(32)
    .frame(width: 670)
    .background(Color.surfaceCanvas)
}

#Preview("더 큰 텍스트 AX5") {
    BookDetailHeaderView(
        book: .mock,
        coverAssetName: Book.mockCoverAssetNames[Book.mock.id],
        averageRating: 4.3,
        reviewCount: 1_000,
        completedReadingCount: 500,
        isGuest: false,
        isWishlisted: false,
        isWishlistUpdating: false,
        onToggleWishlist: {},
        onStartExchangeReading: {},
        onPreviewBook: {}
    )
    .padding(32)
    .frame(width: 670)
    .background(Color.surfaceCanvas)
    .dynamicTypeSize(.accessibility5)
}
