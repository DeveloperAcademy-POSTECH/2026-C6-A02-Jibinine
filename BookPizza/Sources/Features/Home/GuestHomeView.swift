//
//  GuestHomeView.swift
//  BookPizza
//

import SwiftUI

/// 로그인 전 홈 화면입니다. 사용자 데이터 없이 공개 책 목록만 조회합니다.
struct GuestHomeView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.requestAuthentication) private var requestAuthentication
    @Environment(\.selectTab) private var selectTab
    @State private var viewModel: GuestHomeViewModel

    private let coverAssetNames: [Book.ID: String]

    init(
        bookService: any BookService,
        coverAssetNames: [Book.ID: String] = [:]
    ) {
        _viewModel = State(initialValue: GuestHomeViewModel(bookService: bookService))
        self.coverAssetNames = coverAssetNames
    }

    var body: some View {
        AppLayoutReader { layout in
            ScrollView {
                VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
                    TabScreenTitle("홈", accessibilityTitle: voiceOver("tab.home", "홈"))
                    introductionCard
                    bookRecommendationCard(usesCompactLayout: AppLayout.isPhone || layout.isCompact)
                }
                .tabScreenPadding()
                .frame(width: layout.width, alignment: .topLeading)
            }
        }
        .phoneTabHeader("홈", accessibilityTitle: voiceOver("home.title.phone", "RETO, 홈"))
        .background(Color.surfaceCanvas.ignoresSafeArea())
        .navigationTitle("홈")
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await viewModel.loadIfNeeded()
        }
    }
}

private extension GuestHomeView {
    var introductionCard: some View {
        VStack(spacing: Layout.cardContentSpacing) {
            VStack(spacing: Layout.introductionSpacing) {
                ReviewCompletionPizzaView(
                    toppings: RoomCardCharacter.allCases,
                    backgroundColor: .surfaceEmphasized
                )
                .frame(width: Layout.introductionImageWidth,
                       height: Layout.introductionImageWidth * 370 / 280)
                .padding(.top, 20)
                .accessibilityHidden(true)

                VStack(spacing: Layout.messageSpacing) {
                    Text("함께 읽으면 피자 한 판 완성!")
                        .font(Font.Pretendard.title2)
                        .foregroundStyle(Color.textAccent)
                        .accessibilityLabel(voiceOver("home.introduction.title", "함께 읽으면 피자 한 판 완성!"))

                    Text("같은 책을 읽으며 서로의 생각을 나눠요.\n모두가 끝까지 읽으면, 우리만의 피자 한 판이 완성돼요.")
                        .font(Font.Pretendard.caption)
                        .foregroundStyle(Color.textSecondary)
                        .multilineTextAlignment(.center)
                        .accessibilityLabel(voiceOver(
                            "home.guest.introduction.message",
                            "같은 책을 읽으며 서로의 생각을 나눠요.\n모두가 끝까지 읽으면, 우리만의 피자 한 판이 완성돼요."
                        ))
                }
            }

            Button("로그인하고 함께 읽기") {
                requestAuthentication()
            }
            .buttonStyle(.primary(cornerRadius: 12))
            .accessibilityLabel(voiceOver("home.guest.signIn", "로그인하고 함께 읽기"))
        }
        .padding(Layout.cardPadding)
        .frame(maxWidth: .infinity)
        .background(cardBackground)
    }

    func bookRecommendationCard(usesCompactLayout: Bool) -> some View {
        HomeSectionCard(
            title: "어떤 책을 함께 읽어볼까요?",
            accessibilityTitle: voiceOver("home.guest.recommendations", "어떤 책을 함께 읽어볼까요?"),
            iconName: "book",
            iconColor: .iconSecondary,
            titleColor: .iconSecondary,
            titleLineLimit: usesCompactLayout ? 1 : nil,
            titleMinimumScaleFactor: usesCompactLayout ? 0.8 : 1
        ) {
            allBooksButton(usesCompactLayout: usesCompactLayout)
        } content: {
            bookContent
        }
    }

    func allBooksButton(usesCompactLayout: Bool) -> some View {
        Button { selectTab(.bookcase) } label: {
            HStack(spacing: Layout.accessorySpacing) {
                Text(usesCompactLayout ? "전체보기" : "책 전체보기")
                Image(systemName: "chevron.right")
                    .frame(width: usesCompactLayout ? 16 : Layout.accessoryIconSize,
                           height: usesCompactLayout ? 16 : Layout.accessoryIconSize)
            }
            .font(usesCompactLayout ? Font.Pretendard.caption : Font.Pretendard.headline)
            .foregroundStyle(Color.textAccent)
            .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(voiceOver("home.guest.allBooks", "책 전체보기"))
    }

    @ViewBuilder
    var bookContent: some View {
        switch viewModel.loadState {
        case .idle, .loading:
            Color.clear
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(voiceOver("home.guest.books.loading", "책 목록을 불러오는 중이에요."))
                .frame(maxWidth: .infinity)
                .frame(height: Layout.bookContentHeight)

        case .failed:
            VStack(spacing: 12) {
                Text("책 목록을 불러오지 못했어요.")
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textSecondary)
                    .accessibilityLabel(voiceOver("home.guest.books.failed", "책 목록을 불러오지 못했어요."))
                Button("다시 시도") {
                    Task { await viewModel.retryLoading() }
                }
                .font(Font.Pretendard.headline)
                .foregroundStyle(Color.textAccent)
                .accessibilityLabel(voiceOver("room.list.loading.retry", "다시 시도"))
            }
            .frame(maxWidth: .infinity)
            .frame(height: Layout.bookContentHeight)

        case .loaded:
            ScrollView(.horizontal) {
                LazyHStack(spacing: Layout.bookSpacing) {
                    ForEach(viewModel.books) { book in
                        BookCardView(
                            book: book,
                            coverAssetName: coverAssetNames[book.id],
                            presentation: .homeRecommendation,
                            onSelect: { selectTab(.bookcase) }
                        )
                    }
                }
            }
            .scrollIndicators(.hidden)
            .frame(height: Layout.bookContentHeight)
        }
    }

    var cardBackground: some View {
        RoundedRectangle(cornerRadius: Layout.cardCornerRadius)
            .fill(Color.surfaceEmphasized)
            .shadow(color: Color.shadowCard, radius: Layout.cardShadowRadius)
    }

    enum Layout {
        static let sectionSpacing: CGFloat = 32
        static let cardContentSpacing: CGFloat = 32
        static let introductionSpacing: CGFloat = 30
        static let messageSpacing: CGFloat = 8
        static let cardPadding: CGFloat = 20
        static let cardCornerRadius: CGFloat = 12 + cardPadding
        static let cardShadowRadius: CGFloat = 10
        static let introductionImageWidth: CGFloat = 130
        static let accessorySpacing: CGFloat = 4
        static let accessoryIconSize: CGFloat = 24
        static let bookSpacing: CGFloat = 32
        static let bookContentHeight: CGFloat = 201
    }
}

#Preview("Guest Home") {
    let services = AppServices.makeMock(isSignedIn: false)

    NavigationStack {
        GuestHomeView(
            bookService: services.book,
            coverAssetNames: Book.mockCoverAssetNames
        )
    }
}
