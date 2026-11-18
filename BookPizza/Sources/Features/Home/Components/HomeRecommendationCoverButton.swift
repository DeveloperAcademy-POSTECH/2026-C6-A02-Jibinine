import SwiftUI

/// 폰에서는 추천 한마디를 먼저 보여주고, 더보기를 누르면 책 상세로 연결한다.
struct HomeRecommendationCoverButton: View {
    let recommendation: HomeBookRecommendation
    let book: Book?
    let coverHeight: CGFloat
    let accentColor: Color
    let coverAssetName: String?
    let showsRecommendation: Bool
    let onSelect: (Book) -> Void
    @State private var showsInformation = false
    @State private var opensDetailAfterDismiss = false
    @AccessibilityFocusState private var focusesCover: Bool

    var body: some View {
        Button {
            guard let book else { return }
            if showsRecommendation {
                opensDetailAfterDismiss = false
                showsInformation = true
            } else {
                onSelect(book)
            }
        } label: {
            Group {
                if let book {
                    BookCoverView(book: book, coverAssetName: coverAssetName, cornerRadius: 12)
                } else {
                    RoundedRectangle(cornerRadius: 12).fill(Color.surfaceEmphasized)
                        .overlay { Image(systemName: "book.closed").foregroundStyle(Color.textTertiary) }
                }
            }
            .frame(width: BookCoverView.width(forHeight: coverHeight), height: coverHeight)
            .accessibilityHidden(true)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(book == nil)
        .accessibilityLabel(recommendation.title)
        .accessibilityValue(recommendation.description)
        .accessibilityHint(book == nil ? String(localized: "책 정보 준비 중") : (showsRecommendation ? String(localized: "추천 한마디 보기") : String(localized: "책 상세보기")))
        .accessibilityIdentifier("home.recommendation.\(recommendation.bookID ?? recommendation.id)")
        .accessibilityFocused($focusesCover)
        .popover(isPresented: $showsInformation, attachmentAnchor: .rect(.bounds), arrowEdge: .top) {
            if let book {
                HomeRecommendationInformation(book: book, recommendation: recommendation, accentColor: accentColor) {
                    opensDetailAfterDismiss = true
                    showsInformation = false
                }
                .presentationCompactAdaptation(.popover)
                .presentationBackground(Color.surfaceEmphasized)
                .presentationCornerRadius(20)
                .accessibilityAction(.escape) { showsInformation = false }
                .onDisappear {
                    guard opensDetailAfterDismiss else { focusesCover = true; return }
                    opensDetailAfterDismiss = false
                    onSelect(book)
                }
            }
        }
    }
}

private struct HomeRecommendationInformation: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var expandedHeight = 220
    @AccessibilityFocusState private var focusesTitle: Bool
    let book: Book
    let recommendation: HomeBookRecommendation
    let accentColor: Color
    let onShowMore: () -> Void

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                ScrollView { information }
                    .frame(width: 260, height: min(360, expandedHeight))
            } else {
                information
                    .frame(width: 260)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .task { focusesTitle = true }
    }

    private var information: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(book.title)
                    .font(Font.Pretendard.headline)
                    .foregroundStyle(Color.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($focusesTitle)
                Text(book.author)
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textSecondary)
            }
            Text(recommendation.description)
                .font(.custom("GriunMyoeunHeullim-Regular", size: 17, relativeTo: .body))
                .foregroundStyle(accentColor)
            Button(action: onShowMore) {
                Text("더보기")
                    .font(Font.Pretendard.headline)
                    .foregroundStyle(Color.textOnAccent)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Color.actionPrimaryBackground, in: RoundedRectangle(cornerRadius: 12))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("책 상세보기")
            .accessibilityIdentifier("home.recommendation.more")
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(20)
    }
}

#Preview("추천 한마디") {
    let _ = RoomPreviewFonts.registerIfNeeded()
    HomeRecommendationInformation(book: Book.mocks[0], recommendation: RoomCardCharacter.tomato.homeContent.recommendations[0],
                                  accentColor: RoomCardCharacter.tomato.homeAccentColor, onShowMore: {})
        .background(Color.surfaceEmphasized, in: RoundedRectangle(cornerRadius: 20))
        .padding()
}
