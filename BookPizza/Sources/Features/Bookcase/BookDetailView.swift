//
//  BookDetailView.swift
//  BookPizza
//

import SwiftUI

/// 책 상세 데이터 상태와 화면 구성 요소의 조립
struct BookDetailView: View {
    @State private var viewModel: BookDetailViewModel

    private let coverAssetName: String?
    let isWishlisted: Bool
    let isWishlistUpdating: Bool
    let onToggleWishlist: () -> Void
    let onStartExchangeReading: () -> Void

    /// 실제 표지 URL과 Preview 에셋을 분리한 상세 화면 입력 구성
    init(
        viewModel: BookDetailViewModel,
        coverAssetName: String? = nil,
        isWishlisted: Bool,
        isWishlistUpdating: Bool,
        onToggleWishlist: @escaping () -> Void,
        onStartExchangeReading: @escaping () -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        self.coverAssetName = coverAssetName
        self.isWishlisted = isWishlisted
        self.isWishlistUpdating = isWishlistUpdating
        self.onToggleWishlist = onToggleWishlist
        self.onStartExchangeReading = onStartExchangeReading
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
                BookDetailHeaderView(
                    book: viewModel.book,
                    coverAssetName: coverAssetName,
                    averageRating: viewModel.averageRating,
                    reviewCount: viewModel.reviewCount,
                    completedReadingCount: viewModel.completedReadingCount,
                    isWishlisted: isWishlisted,
                    isWishlistUpdating: isWishlistUpdating,
                    onToggleWishlist: onToggleWishlist,
                    onStartExchangeReading: onStartExchangeReading
                )

                BookDescriptionSection(summary: viewModel.book.summary)
            }
            .padding(.horizontal, Layout.horizontalPadding)
            .padding(.vertical, Layout.verticalPadding)
        }
        .background(Color.surfaceCanvas)
        .navigationTitle("책 상세보기")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.loadIfNeeded()
        }
    }
}

private extension BookDetailView {
    enum Layout {
        static let sectionSpacing: CGFloat = 32
        static let horizontalPadding: CGFloat = 32
        static let verticalPadding: CGFloat = 32
    }
}

/// 상세 화면 내부 전용 책 소개 영역
private struct BookDescriptionSection: View {
    let summary: String

    /// 책 소개 확장 상태
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
            Text("책 소개")
                .font(Font.Pretendard.title2)
                .foregroundStyle(Color.textPrimary)

            VStack(alignment: .trailing, spacing: Layout.contentSpacing) {
                if isExpanded {
                    summaryText
                } else {
                    summaryText
                        .lineLimit(Layout.collapsedLineLimit, reservesSpace: true)
                }

                Button(isExpanded ? "접기" : "전체보기") {
                    isExpanded.toggle()
                }
                .font(Font.Pretendard.label)
                .foregroundStyle(Color.textAccent)
                .buttonStyle(.plain)
                .accessibilityLabel(isExpanded ? "책 소개 접기" : "책 소개 전체보기")
            }
            .padding(.horizontal, Layout.horizontalPadding)
            .padding(.vertical, Layout.verticalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Color.surfaceCard,
                in: .rect(cornerRadius: Layout.cornerRadius)
            )
        }
    }
}

private extension BookDescriptionSection {
    /// 축약·전체 상태가 공유하는 책 소개 표현
    var summaryText: some View {
        Text(summary)
            .font(Font.Pretendard.caption)
            .foregroundStyle(Color.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    enum Layout {
        static let sectionSpacing: CGFloat = 12
        static let contentSpacing: CGFloat = 8
        static let horizontalPadding: CGFloat = 20
        static let verticalPadding: CGFloat = 16
        static let cornerRadius: CGFloat = 16
        static let collapsedLineLimit = 3
    }
}

#Preview {
    @Previewable @State var isWishlisted = true

    let services = AppServices.mock
    let viewModel = BookDetailViewModel(
        book: .mock,
        userID: AppUser.mock.id,
        reviewService: services.review,
        userService: services.user,
        completedReadingCount: 500
    )

    NavigationStack {
        BookDetailView(
            viewModel: viewModel,
            coverAssetName: Book.mockCoverAssetNames[Book.mock.id],
            isWishlisted: isWishlisted,
            isWishlistUpdating: false,
            onToggleWishlist: { isWishlisted.toggle() },
            onStartExchangeReading: {}
        )
    }
}
