//
//  BookDetailHeaderView.swift
//  BookPizza
//

import SwiftUI

/// 책 상세 상단 정보와 주요 동작 구성
struct BookDetailHeaderView: View {
    @Environment(\.appWindowLayout) private var windowLayout
    private var usesCompactLayout: Bool { windowLayout.usesCompactLayout }
    private var coverWidth: CGFloat { usesCompactLayout ? 60 : 127 }
    private var coverHeight: CGFloat { BookCoverView.height(forWidth: coverWidth) }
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

    private var tabletContent: some View {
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
            coverAssetName: coverAssetName,
            cornerRadius: Layout.coverCornerRadius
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
                    .lineLimit(2)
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
                Text(secondaryMetadata)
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
                    .frame(width: 1, height: Layout.metadataDividerHeight)
                    .accessibilityHidden(true)

                Text(secondaryMetadata)
                    .lineLimit(1)
            }

            VStack(alignment: .leading, spacing: Layout.compactMetadataSpacing) {
                primaryMetadataText
                Text(secondaryMetadata)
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
        .accessibilityLabel("평균 별점")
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
        Label {
            Text("\(count.formatted())판의 피자가 완성된 책이에요.")
                .font(usesCompactLayout ? Font.Pretendard.caption3 : Font.Pretendard.caption)
        } icon: {
            Image("pizza")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: Layout.summaryIconSize, height: Layout.summaryIconSize)
                .accessibilityHidden(true)
        }
        .foregroundStyle(Color.textAccent)
    }

    /// 위시리스트와 교환독서 시작 동작
    var actionButtons: some View {
        HStack(spacing: actionSpacing) {
            Button(action: onToggleWishlist) {
                Image(isWishlisted ? "heart-fill" : "heart")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(Color.iconAccent)
                    .frame(width: Layout.actionIconSize, height: Layout.actionIconSize)
                    .frame(width: Layout.actionHeight, height: Layout.actionHeight)
                    .background(Color.actionSecondaryBackground, in: .rect(cornerRadius: Layout.actionCornerRadius))
                    .accessibilityHidden(true)
            }
            .buttonStyle(.plain)
            .disabled(isWishlistUpdating)
            .accessibilityLabel(isGuest ? "로그인 후 위시리스트에 추가" : "위시리스트")
            .accessibilityValue(isGuest ? "" : (isWishlisted ? "담김" : "담기지 않음"))

            if isGuest, showsPreviewAction {
                primaryActionButton(title: "책 미리보기", action: onPreviewBook)
                    .accessibilityLabel(previewAccessibilityLabel)
            } else {
                primaryActionButton(title: "교환독서 시작하기", action: onStartExchangeReading)

                if showsPreviewAction {
                    Button(action: onPreviewBook) {
                    Text("책 미리보기")
                        .font(usesCompactLayout ? Font.Pretendard.bodySmall : Font.Pretendard.headline)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, usesCompactLayout ? 4 : 0)
                        .foregroundStyle(Color.textAccent)
                        .frame(maxWidth: .infinity, minHeight: Layout.actionHeight)
                        .background(
                            Color.actionSecondaryBackground,
                            in: .rect(cornerRadius: Layout.actionCornerRadius)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(previewAccessibilityLabel)
                }
            }
        }
    }

    func primaryActionButton(title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(usesCompactLayout ? Font.Pretendard.bodySmall : Font.Pretendard.headline)
                .multilineTextAlignment(.center)
                .padding(.horizontal, usesCompactLayout ? 4 : 0)
                .foregroundStyle(Color.textOnAccent)
                .frame(maxWidth: .infinity, minHeight: Layout.actionHeight)
                .background(
                    Color.actionPrimaryBackground,
                    in: .rect(cornerRadius: Layout.actionCornerRadius)
                )
        }
        .buttonStyle(.plain)
    }

    var previewAccessibilityLabel: String {
        "최대 \(ReadingPageSequence.previewPageLimit)쪽까지 미리보기"
    }

    var primaryMetadataText: some View {
        Text(book.bibliographicSubtitle)
            .accessibilityLabel(book.bibliographicAccessibilityText)
    }

    var secondaryMetadata: String {
        guard let pageCount = book.pageCount, pageCount > 0 else {
            return book.genre
        }

        return "\(book.genre) · \(pageCount)쪽"
    }

    var ratingDescription: String {
        guard let formattedAverageRating else {
            return "평가 없음 (\(reviewCount.formatted())개의 리뷰)"
        }

        return "\(formattedAverageRating) (\(reviewCount.formatted())개의 리뷰)"
    }

    var formattedAverageRating: String? {
        averageRating?.formatted(.number.precision(.fractionLength(1)))
    }

    var ratingAccessibilityValue: String {
        if isGuest { return "로그인 후 확인할 수 있어요." }
        guard let formattedAverageRating else { return "표시할 별점 없음" }
        return "\(formattedAverageRating)점, 리뷰 \(reviewCount.formatted())개"
    }
}

private extension BookDetailHeaderView {
    enum Layout {
        static let coverCornerRadius: CGFloat = 8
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
