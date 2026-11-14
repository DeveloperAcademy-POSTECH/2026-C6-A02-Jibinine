import SwiftUI

struct HomeRecommendationCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let recommendation: HomeBookRecommendation
    let book: Book?
    let accentColor: Color
    let coverAssetName: String?
    let onSelect: (Book) -> Void

    var body: some View {
        Button {
            if let book { onSelect(book) }
        } label: {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
            layout {
                if let book {
                    BookCoverView(book: book, coverAssetName: coverAssetName, cornerRadius: 12)
                        .frame(width: 110, height: 165)
                        .accessibilityHidden(true)
                } else {
                    RoundedRectangle(cornerRadius: 12).fill(Color.surfaceEmphasized)
                        .frame(width: 110, height: 165)
                        .overlay { Image(systemName: "book.closed").foregroundStyle(Color.textTertiary) }
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text(recommendation.title)
                        .font(Font.Pretendard.title).tracking(-0.44)
                        .foregroundStyle(Color.textPrimary)
                    Text(book.map { "\($0.bibliographicSubtitle) | \($0.genre)" } ?? "책 정보 준비 중")
                        .font(Font.Pretendard.body)
                        .foregroundStyle(Color.textSecondary)
                    Spacer(minLength: 8)
                    Text(recommendation.description)
                        .font(.custom("GriunMyoeunHeullim-Regular", size: 15, relativeTo: .body))
                        .foregroundStyle(accentColor)
                }
                .frame(maxWidth: .infinity, minHeight: 165, alignment: .topLeading)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(book == nil)
        .accessibilityElement(children: .combine)
        .accessibilityHint(book == nil ? "" : "책 상세보기")
    }
}
