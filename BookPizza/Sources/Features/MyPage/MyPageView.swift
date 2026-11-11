//
//  MyPageView.swift
//  BookPizza
//
//  Created by kosoobin on 10/6/26.
//

import SwiftUI

/// 마이페이지 탭
/// - 계정관리(닉네임) / 책 위시리스트 / 내가 쓴 리뷰 / 하단 약관 링크
struct MyPageView: View {
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.voiceOverLocalization) private var voiceOver
    /// 마이페이지에서 이동하는 화면
    enum Route: Hashable {
        case settings
        case wishlist
        case reviews
    }
    
    @Environment(SessionStore.self) private var session
    @Environment(\.selectTab) private var selectTab
    @Environment(\.isDuoDevice) private var isDuoDevice
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var viewModel: MyPageViewModel
    /// 마이페이지 안의 이동 경로. 화면과 같은 위치에서 관리해 iPadOS 18의 중복 push를 피한다.
    @State private var path: [Route] = []
    private let isActive: Bool
    /// 위시리스트 책을 눌렀을 때 띄울 책 상세 (nil이면 닫힘)
    @State private var detailSelection: WishlistBookDetailSelection?
    
    // State(initialValue:) : 처음 한 번만 그 값을 쓰고 그다음부터 새로 들어오는 값은 무시하고 처음 것을 계속 유지함
    // 부모가 ViewModel을 다시 만들어 넘겨도 마이페이지는 처음 만든 ViewModel과 그 안의 데이터를 그대로 씀
    init(viewModel: MyPageViewModel, isActive: Bool = true) {
        _viewModel = State(initialValue: viewModel)
        self.isActive = isActive
    }
    
    var body: some View {
        NavigationStack(path: $path) {
            GeometryReader { geometry in
                ScrollView {
                    VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
                        TabScreenTitle("마이페이지", accessibilityTitle: voiceOver("tab.myPage", "마이페이지"))
                        content
                        Spacer(minLength: 0)
                        MyPageFooterView()
                    }
                    .tabScreenPadding()
                    // 내용이 짧아도 하단 링크가 화면 맨 아래에 붙도록 최소 높이 = 화면 높이
                    .frame(minHeight: geometry.size.height, alignment: .top)
                }
            }
            .phoneTabHeader("마이페이지", accessibilityTitle: voiceOver("profile.phoneTitle", "RETO, 마이페이지"))
            .background(Color.surfaceCanvas)
            .toolbar(.hidden, for: .navigationBar)
            .minimalNavigationBackButtonTitle()
            .navigationDestination(for: Route.self) { route in
                destination(for: route)
            }
            // 화면에 들어올 때마다 새로 불러옴 (다른 탭에서 위시리스트가 바뀌었을 수 있음)
            // 메인 탭 선택 여부가 바뀐 때 이전 작업은 취소되고 새 task가 시작됨
            // 마이페이지 탭이 선택된 경우에만 서버의 최신 위시리스트와 프로필을 다시 불러옴
            .task(id: isActive) {
                guard isActive else { return }
                let phase = viewModel.loadState == .loaded ? "refresh" : "initial"
                await PerformanceSignpost.$loadingContext.withValue("mypage request=\(UUID().uuidString) phase=\(phase)") {
                    await PerformanceSignpost.measureLoading("MyPageLoad") {
                        await viewModel.load()
                    }
                    PerformanceSignpost.loadingEvent("MyPageLoadState", detail: "state=\(viewModel.loadState)")
                }
            }
            .onAppear {
                PerformanceSignpost.loadingEvent("MyPageRootAppeared", detail: "active=\(isActive) state=\(viewModel.loadState)")
            }
            .myPageFeedbackToast(viewModel)
            .wishlistBookDetail(selection: $detailSelection, viewModel: viewModel)
        }
        // 목적지별 modifier 대신 경로와 함께 제어해야 push/pop 전환과 탭바 복원이 동시에 끝난다.
        .toolbar(path.isEmpty ? .visible : .hidden, for: .tabBar)
    }
    
    // MARK: - 본문 (로딩 상태별)
    
    @ViewBuilder
    private var content: some View {
        switch viewModel.loadState {
        case .idle, .loading:
            ProgressView()
                .controlSize(.large)
                .frame(maxWidth: .infinity, minHeight: Layout.stateMinimumHeight)
                .accessibilityLabel(voiceOver("profile.loading", "마이페이지 불러오는 중"))
            
        case .failed:
            ContentUnavailableView {
                Label("정보를 불러오지 못했어요", systemImage: "exclamationmark.triangle")
                    .accessibilityLabel(voiceOver("profile.loadFailed", "정보를 불러오지 못했어요"))
            } description: {
                Text("네트워크 연결을 확인한 후 다시 시도해 주세요.")
                    .accessibilityLabel(voiceOver("books.library.checkConnection", "네트워크 연결을 확인한 후 다시 시도해 주세요."))
            } actions: {
                Button("다시 시도") {
                    Task { await viewModel.load() }
                }
                .accessibilityLabel(voiceOver("room.list.loading.retry", "다시 시도"))
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, minHeight: Layout.stateMinimumHeight)
            
        case .loaded:
            profileSection
            wishlistSection
            reviewSection
        }
    }
    
    // MARK: - 계정관리
    
    private var profileSection: some View {
        HStack {
            // 위시리스트·리뷰처럼 섹션 제목을 눌러도 설정(계정관리)으로 이동
            NavigationLink(value: Route.settings) {
                MyPageSectionHeader(title: "계정관리")
            }
            .buttonStyle(.plain)
            .accessibilityLabel(voiceOver("profile.section", "계정관리"))
            .accessibilityHint(voiceOver("profile.settings.linkHint", "닉네임 수정, 앱 알림 설정, 로그아웃, 회원 탈퇴를 할 수 있어요"))
            
            Spacer()
            
            // 닉네임 + 연필 → 설정 (닉네임 수정)
            NavigationLink(value: Route.settings) {
                HStack(spacing: Layout.profileSpacing) {
                    Text(viewModel.nickname)
                        .font(Font.Pretendard.body)
                        .foregroundStyle(Color.textPrimary)
                    
                    Image("gear")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: Layout.penIconSize, height: Layout.penIconSize)
                        .foregroundStyle(Color.iconSecondary)
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(voiceOver("profile.settings.link", "닉네임: \(viewModel.nickname), 설정"))
            // 톱니바퀴만 보고는 무엇이 있는지 알 수 없어서 설정 화면의 내용을 미리 알려준다
            .accessibilityHint(voiceOver("profile.settings.linkHint", "닉네임 수정, 앱 알림 설정, 로그아웃, 회원 탈퇴를 할 수 있어요"))
        }
    }
    
    // MARK: - 책 위시리스트
    
    private var wishlistSection: some View {
        VStack(alignment: .leading, spacing: Layout.sectionHeaderSpacing) {
            NavigationLink(value: Route.wishlist) {
                MyPageSectionHeader(title: "책 위시리스트")
            }
            .buttonStyle(.plain)
            // 섹션 제목이자 전체보기 버튼: 몇 권인지 먼저 듣고, 누르면 전체 목록이 열린다는 걸 알려준다
            .accessibilityLabel(voiceOver("profile.wishlist.count", "책 위시리스트 \(viewModel.wishlistBooks.count)권"))
            .accessibilityHint(voiceOver("profile.wishlist.all", "위시리스트 전체보기"))
            
            if viewModel.wishlistBooks.isEmpty {
                MyPageEmptyView(
                    message: "위시리스트가 비어 있어요.",
                    imageName: "pizza-heart-broken",
                    buttonTitle: "책 살펴보기",
                    buttonHint: voiceOver("profile.browseBooks.hint", "책장 탭으로 이동해요"),
                    spokenMessage: voiceOver("profile.wishlist.empty", "위시리스트가 비어 있어요."),
                    spokenButtonTitle: voiceOver("profile.browseBooks", "책 살펴보기")
                ) {
                    selectTab(.bookcase)
                }
            } else {
                wishlistScroller
            }
        }
    }
    
    /// 위시리스트 책 가로 스크롤 (화면 오른쪽 끝까지 이어지도록 좌우 여백 밖으로 확장)
    private var wishlistScroller: some View {
        // 좁은 화면은 책장과 같은 카드 너비·간격을 사용한다
        let compactMetrics: BookGridMetrics? = windowLayout.usesCompactLayout
            ? BookGridMetrics(
                availableWidth: max(0, windowLayout.width - windowLayout.horizontalPadding * 2),
                usesCompactLayout: true,
                isDuoDevice: isDuoDevice,
                horizontalSizeClass: horizontalSizeClass,
                dynamicTypeSize: dynamicTypeSize
            )
            : nil

        return ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: compactMetrics?.spacing ?? Layout.bookSpacing) {
                ForEach(viewModel.wishlistBooks) { book in
                    BookCardView(
                        book: book,
                        compactWidth: compactMetrics?.cardWidth,
                        isWishlisted: true,
                        isWishlistUpdating: viewModel.isUpdatingWishlist(book),
                        presentation: .wishlist,
                        onSelect: {
                            // 커버는 애니메이션 없이 열고, 시트만 BookDetailCoverContainer가 올린다
                            detailSelection = WishlistBookDetailSelection(
                                books: viewModel.wishlistBooks,
                                initialBookID: book.id
                            )
                        },
                        onToggleWishlist: {
                            Task { await viewModel.toggleWishlist(book) }
                        }
                    )
                }
            }
        }
        .scrollIndicators(.hidden)
        // 가로 ScrollView는 세로로 남는 공간을 다 차지하려 해서 높이를 카드 높이로 고정. 프레임 고정 안하면 Spacer()가 세로 공간도 다 먹음
        // 좁은 화면 카드는 너비에 따라 높이가 정해져서 내용 높이에 맞춘다
        .frame(height: compactMetrics == nil ? BookCardView.wishlistHeight : nil)
        .fixedSize(horizontal: false, vertical: compactMetrics != nil)
        .contentMargins(.horizontal, windowLayout.horizontalPadding, for: .scrollContent)
        .padding(.horizontal, -windowLayout.horizontalPadding)
    }
    
    // MARK: - 내가 쓴 리뷰
    
    private var reviewSection: some View {
        VStack(alignment: .leading, spacing: Layout.sectionHeaderSpacing) {
            NavigationLink(value: Route.reviews) {
                MyPageSectionHeader(title: "내가 쓴 리뷰")
            }
            .buttonStyle(.plain)
            .accessibilityLabel(voiceOver("profile.reviews.count", "내가 쓴 리뷰 \(viewModel.reviewItems.count)개"))
            .accessibilityHint(voiceOver("profile.reviews.all", "리뷰 전체보기"))
            
            if viewModel.reviewItems.isEmpty {
                MyPageEmptyView(message: "작성한 리뷰가 없어요.", spokenMessage: voiceOver("profile.reviews.empty", "작성한 리뷰가 없어요."))
            } else {
                LazyVGrid(columns: Layout.reviewColumns, spacing: Layout.reviewSpacing) {
                    ForEach(viewModel.previewReviewItems) { item in
                        MyReviewCardView(item: item)
                    }
                }
            }
        }
    }
    
    // MARK: - 화면 이동
    
    @ViewBuilder
    private func destination(for route: Route) -> some View {
        switch route {
        case .settings:
            SettingsView(
                viewModel: SettingsViewModel(
                    userId: viewModel.userId,
                    services: session.services,
                    user: viewModel.user // 마이페이지에서 이미 받은 정보로 바로 채움
                )
            )
        case .wishlist:
            WishlistView(viewModel: viewModel)
        case .reviews:
            MyReviewListView(viewModel: viewModel)
        }
    }
}

private extension MyPageView {
    enum Layout {
        /// 타이틀 · 프로필 · 위시리스트 · 리뷰 사이 (타이틀 아래 간격은 TabScreenLayout.titleSpacing과 같은 값)
        static let sectionSpacing: CGFloat = 32
        /// 섹션 제목과 내용 사이
        static let sectionHeaderSpacing: CGFloat = 12
        static let profileSpacing: CGFloat = 10
        static let penIconSize: CGFloat = 20
        static let bookSpacing: CGFloat = 16
        static let reviewSpacing: CGFloat = 16
        static let reviewColumns = [
            GridItem(.flexible(), spacing: reviewSpacing, alignment: .top),
            GridItem(.flexible(), spacing: reviewSpacing, alignment: .top)
        ]
        static let stateMinimumHeight: CGFloat = 300
    }
}

#Preview("데이터 있음") {
    let session = SessionStore(services: .mock)
    MyPageView(viewModel: MyPageViewModel(userId: "user-1", services: session.services))
        .environment(session)
        .environment(BookDetailOverlayCoordinator())
}

#Preview("비어 있음") {
    // user-2: 위시리스트, 리뷰 모두 없음
    let session = SessionStore(services: .mock)
    MyPageView(viewModel: MyPageViewModel(userId: "user-2", services: session.services))
        .environment(session)
        .environment(BookDetailOverlayCoordinator())
}
