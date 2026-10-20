//
//  BookDetailHeaderView.swift
//  BookPizza
//

import SwiftUI

/// 책 상세 상단 정보와 주요 동작 구성
struct BookDetailHeaderView: View {
    let book: Book
    private let coverAssetName: String?
    let averageRating: Double?
    let reviewCount: Int
    let completedReadingCount: Int?
    let isWishlisted: Bool
    let isWishlistUpdating: Bool
    let onToggleWishlist: () -> Void
    let onStartExchangeReading: () -> Void

    /// Preview 에셋과 실제 표지 URL을 분리한 입력 구성
    init(
        book: Book,
        coverAssetName: String? = nil,
        averageRating: Double?,
        reviewCount: Int,
        completedReadingCount: Int?,
        isWishlisted: Bool,
        isWishlistUpdating: Bool,
        onToggleWishlist: @escaping () -> Void,
        onStartExchangeReading: @escaping () -> Void
    ) {
        self.book = book
        self.coverAssetName = coverAssetName
        self.averageRating = averageRating
        self.reviewCount = reviewCount
        self.completedReadingCount = completedReadingCount
        self.isWishlisted = isWishlisted
        self.isWishlistUpdating = isWishlistUpdating
        self.onToggleWishlist = onToggleWishlist
        self.onStartExchangeReading = onStartExchangeReading
    }

    var body: some View {
        HStack(alignment: .top, spacing: Layout.contentSpacing) {
            coverImage

            VStack(alignment: .leading, spacing: 0) {
                bookInformation

                Spacer(minLength: Layout.minimumInformationSpacing)

                actionButtons
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, minHeight: Layout.coverHeight, alignment: .leading)
    }
}

private extension BookDetailHeaderView {
    /// 로컬 에셋 또는 Book 모델의 원격 URL 표지
    var coverImage: some View {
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
        .frame(width: Layout.coverWidth, height: Layout.coverHeight)
        .clipShape(.rect(cornerRadius: Layout.coverCornerRadius))
        .accessibilityHidden(true)
    }

    /// Firebase Storage 다운로드 URL 검증
    var coverURL: URL? {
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

    /// 책 제목과 서지·평가 정보
    var bookInformation: some View {
        VStack(alignment: .leading, spacing: Layout.informationSpacing) {
            VStack(alignment: .leading, spacing: Layout.titleSpacing) {
                Text(book.title)
                    .font(Font.Pretendard.title)
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(2)

                metadata
            }

            ratingSummary

            if let completedReadingCount {
                completedReadingSummary(count: completedReadingCount)
            }
        }
    }

    /// 가로 공간에 따른 서지 정보 재배치
    var metadata: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Layout.metadataSpacing) {
                Text(primaryMetadata)
                    .lineLimit(1)

                Rectangle()
                    .fill(Color.borderSubtle)
                    .frame(width: 1, height: Layout.metadataDividerHeight)
                    .accessibilityHidden(true)

                Text(secondaryMetadata)
                    .lineLimit(1)
            }

            VStack(alignment: .leading, spacing: Layout.compactMetadataSpacing) {
                Text(primaryMetadata)
                Text(secondaryMetadata)
            }
        }
        .font(Font.Pretendard.body)
        .foregroundStyle(Color.textPrimary)
    }

    /// 0.5점 단위 별점과 리뷰 요약
    var ratingSummary: some View {
        HStack(spacing: Layout.ratingContentSpacing) {
            StarRatingView(rating: averageRating)

            Text(ratingDescription)
                .font(Font.Pretendard.caption)
                .foregroundStyle(Color.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    /// 완독 인원 집계 안내
    func completedReadingSummary(count: Int) -> some View {
        Label {
            Text("\(count.formatted())판의 피자가 완성된 책이에요.")
                .font(Font.Pretendard.caption)
        } icon: {
            Image("pizza")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: Layout.summaryIconSize, height: Layout.summaryIconSize)
        }
        .foregroundStyle(Color.textAccent)
    }

    /// 위시리스트와 교환독서 시작 동작
    var actionButtons: some View {
        HStack(spacing: Layout.actionSpacing) {
            Button(action: onToggleWishlist) {
                Image(isWishlisted ? "heart-fill" : "heart")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(Color.iconOnAccent)
                    .frame(width: Layout.actionIconSize, height: Layout.actionIconSize)
                    .frame(width: Layout.actionHeight, height: Layout.actionHeight)
                    .background(Color.actionSecondaryBackground, in: .rect(cornerRadius: Layout.actionCornerRadius))
            }
            .buttonStyle(.plain)
            .disabled(isWishlistUpdating)
            .accessibilityLabel(isWishlisted ? "위시리스트에서 제거" : "위시리스트에 추가")

            Button(action: onStartExchangeReading) {
                Text("교환독서 시작하기")
                    .font(Font.Pretendard.headline)
                    .foregroundStyle(Color.textOnAccent)
                    .frame(maxWidth: .infinity, minHeight: Layout.actionHeight)
                    .background(Color.actionPrimaryBackground, in: .rect(cornerRadius: Layout.actionCornerRadius))
            }
            .buttonStyle(.plain)
        }
    }

    /// 표지 URL 부재 또는 다운로드 실패 상태
    var coverPlaceholder: some View {
        Color.surfaceCard
    }

    /// 원격 표지 다운로드 진행 상태
    var coverLoadingPlaceholder: some View {
        ZStack {
            Color.surfaceCard
            ProgressView()
        }
    }

    var primaryMetadata: String {
        book.bibliographicSubtitle
    }

    var secondaryMetadata: String {
        guard let pageCount = book.pageCount, pageCount > 0 else {
            return book.genre
        }

        return "\(book.genre) · \(pageCount)쪽"
    }

    var ratingDescription: String {
        guard let averageRating else {
            return "평가 없음 (\(reviewCount.formatted())개의 리뷰)"
        }

        return "\(averageRating.formatted(.number.precision(.fractionLength(1)))) (\(reviewCount.formatted())개의 리뷰)"
    }

}

private extension BookDetailHeaderView {
    enum Layout {
        static let coverWidth: CGFloat = 127
        static let coverHeight: CGFloat = 231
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
        static let actionSpacing: CGFloat = 12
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
        isWishlisted: isWishlisted,
        isWishlistUpdating: false,
        onToggleWishlist: { isWishlisted.toggle() },
        onStartExchangeReading: {}
    )
    .padding(32)
    .frame(width: 670)
    .background(Color.surfaceCanvas)
}
