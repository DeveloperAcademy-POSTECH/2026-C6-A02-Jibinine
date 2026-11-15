import SwiftUI

struct HomeRecommendationCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let recommendation: HomeBookRecommendation
    let book: Book?
    let accentColor: Color
    let coverAssetName: String?
    let onSelect: (Book) -> Void
    var usesCompactInformation = false

    private var coverHeight: CGFloat { usesCompactInformation ? 96 : 165 }

    var body: some View {
        Button {
            if let book { onSelect(book) }
        } label: {
            let layout = dynamicTypeSize.isAccessibilitySize || usesCompactInformation
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
            layout {
                if let book {
                    BookCoverView(book: book, coverAssetName: coverAssetName, cornerRadius: 12)
                        .frame(width: BookCoverView.width(forHeight: coverHeight), height: coverHeight)
                        .accessibilityHidden(true)
                } else {
                    RoundedRectangle(cornerRadius: 12).fill(Color.surfaceEmphasized)
                        .frame(width: BookCoverView.width(forHeight: coverHeight), height: coverHeight)
                        .overlay { Image(systemName: "book.closed").foregroundStyle(Color.textTertiary) }
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: usesCompactInformation ? 6 : 12) {
                    Text(recommendation.title)
                        .font(usesCompactInformation ? Font.Pretendard.headline : Font.Pretendard.title).tracking(-0.44)
                        .foregroundStyle(Color.textPrimary)
                    Text(book.map { "\($0.bibliographicSubtitle) | \($0.genre)" } ?? "책 정보 준비 중")
                        .font(usesCompactInformation ? Font.Pretendard.caption : Font.Pretendard.body)
                        .foregroundStyle(Color.textSecondary)
                    if !usesCompactInformation { Spacer(minLength: 8) }
                    Text(recommendation.description)
                        .font(.custom("GriunMyoeunHeullim-Regular", size: usesCompactInformation ? 13 : 15, relativeTo: .body))
                        .foregroundStyle(accentColor)
                }
                .frame(maxWidth: .infinity, minHeight: usesCompactInformation ? 0 : 165, alignment: .topLeading)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, usesCompactInformation ? 0 : 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(book == nil)
        .accessibilityElement(children: .combine)
        .accessibilityHint(book == nil ? "" : "책 상세보기")
    }
}
