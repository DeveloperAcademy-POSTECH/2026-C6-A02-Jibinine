//
//  MyPageView.swift
//  BookPizza
//
//  Created by kosoobin on 10/6/26.
//

import SwiftUI

/// 마이페이지 탭
/// - 프로필(닉네임) / 책 위시리스트 / 내가 쓴 리뷰 / 하단 약관 링크
struct MyPageView: View {
    /// 마이페이지에서 이동하는 화면
    enum Route: Hashable {
        case settings
        case wishlist
        case reviews
    }
    
    @Environment(SessionStore.self) private var session
    @State private var viewModel: MyPageViewModel
    
    init(viewModel: MyPageViewModel) {
        _viewModel = State(initialValue: viewModel)
    }
    
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
                    titleRow
                    content
                    Spacer(minLength: 0)
                    footer
                }
                .padding(.horizontal, Layout.horizontalPadding)
                .padding(.vertical, Layout.verticalPadding)
                // 내용이 짧아도 하단 링크가 화면 맨 아래에 붙도록 최소 높이 = 화면 높이
                .frame(minHeight: geometry.size.height, alignment: .top)
            }
        }
        .background(Color.surfaceCanvas)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(for: Route.self) { route in
            destination(for: route)
        }
        // 화면에 들어올 때마다 새로 불러옴 (다른 탭에서 위시리스트가 바뀌었을 수 있음)
        // .task: 이 뷰가 화면에 나타날 때 이 작업을 실행하고 화면에서 사라지면 작업을 취소함
        // 여튼 처음 한 번만 실행되는게 아니라 나타날 때마다 실행 됨
        // 덕분에 책장에서 위시리스트를 바꾸거나 닉네임을 수정한게 바로바로 반영이 됨
        .task {
            await viewModel.load()
        }
        .overlay(alignment: .bottom) {
            feedbackOverlay
        }
        .animation(.easeInOut(duration: Layout.feedbackAnimationDuration), value: viewModel.feedback?.id)
        .task(id: viewModel.feedback?.id) {
            await dismissFeedbackAfterDelay()
        }
    }
    
    // MARK: - 상단
    
    private var titleRow: some View {
        Text("마이페이지")
            .font(Font.Pretendard.display)
            .tracking(Layout.displayTracking)
            .foregroundStyle(Color.textPrimary)
            .accessibilityAddTraits(.isHeader)
    }
    
    // MARK: - 본문 (로딩 상태별)
    
    @ViewBuilder
    private var content: some View {
        switch viewModel.loadState {
        case .idle, .loading:
            ProgressView()
                .controlSize(.large)
                .frame(maxWidth: .infinity, minHeight: Layout.stateMinimumHeight)
                .accessibilityLabel("마이페이지 불러오는 중")
            
        case .failed:
            ContentUnavailableView {
                Label("정보를 불러오지 못했어요", systemImage: "exclamationmark.triangle")
            } description: {
                Text("네트워크 연결을 확인한 후 다시 시도해 주세요.")
            } actions: {
                Button("다시 시도") {
                    Task { await viewModel.load() }
                }
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, minHeight: Layout.stateMinimumHeight)
            
        case .loaded:
            profileSection
            wishlistSection
            reviewSection
        }
    }
    
    // MARK: - 프로필
    
    private var profileSection: some View {
        HStack {
            MyPageSectionHeader(title: "프로필", showsChevron: false)
            
            Spacer()
            
            // 닉네임 + 연필 → 설정 (닉네임 수정)
            NavigationLink(value: Route.settings) {
                HStack(spacing: Layout.profileSpacing) {
                    Text(viewModel.nickname)
                        .font(Font.Pretendard.body)
                        .foregroundStyle(Color.textPrimary)
                    
                    Image("pen")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: Layout.penIconSize, height: Layout.penIconSize)
                        .foregroundStyle(Color.iconSecondary)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(viewModel.nickname), 설정")
        }
    }
    
    // MARK: - 책 위시리스트
    
    private var wishlistSection: some View {
        VStack(alignment: .leading, spacing: Layout.sectionHeaderSpacing) {
            NavigationLink(value: Route.wishlist) {
                MyPageSectionHeader(title: "책 위시리스트")
            }
            .buttonStyle(.plain)
            
            if viewModel.wishlistBooks.isEmpty {
                MyPageEmptyView(
                    message: "위시리스트가 비어 있어요.",
                    imageName: "pizza-heart-broken",
                    buttonTitle: "책 살펴보기"
                ) {
                    // TODO: Step 5 - 책장 탭으로 이동
                }
            } else {
                wishlistScroller
            }
        }
    }
    
    /// 위시리스트 책 가로 스크롤 (화면 오른쪽 끝까지 이어지도록 좌우 여백 밖으로 확장)
    private var wishlistScroller: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: Layout.bookSpacing) {
                ForEach(viewModel.wishlistBooks) { book in
                    BookCardView(
                        book: book,
                        coverAssetName: Book.mockCoverAssetNames[book.id],
                        isWishlisted: true,
                        isWishlistUpdating: viewModel.isUpdatingWishlist(book),
                        presentation: .wishlist,
                        onSelect: {
                            // TODO: Step 4 - 책 상세 열기
                        },
                        onToggleWishlist: {
                            Task { await viewModel.removeFromWishlist(book) }
                        }
                    )
                }
            }
        }
        .scrollIndicators(.hidden)
        // 가로 ScrollView는 세로로 남는 공간을 다 차지하려 해서 높이를 카드 높이로 고정. 프레임 고정 안하면 Spacer()가 세로 공간도 다 먹음
        .frame(height: Layout.wishlistHeight)
        .contentMargins(.horizontal, Layout.horizontalPadding, for: .scrollContent)
        .padding(.horizontal, -Layout.horizontalPadding)
    }
    
    // MARK: - 내가 쓴 리뷰
    
    private var reviewSection: some View {
        VStack(alignment: .leading, spacing: Layout.sectionHeaderSpacing) {
            NavigationLink(value: Route.reviews) {
                MyPageSectionHeader(title: "내가 쓴 리뷰")
            }
            .buttonStyle(.plain)
            
            if viewModel.reviewItems.isEmpty {
                MyPageEmptyView(message: "작성한 리뷰가 없어요.")
            } else {
                LazyVGrid(columns: Layout.reviewColumns, spacing: Layout.reviewSpacing) {
                    ForEach(viewModel.previewReviewItems) { item in
                        MyReviewCardView(item: item)
                    }
                }
            }
        }
    }
    
    // MARK: - 하단 링크
    
    private var footer: some View {
        // TODO: 이용약관 / 개인정보처리방침 / 오류신고 연결할 곳이 정해지면 링크로 교체
        HStack(spacing: Layout.footerSpacing) {
            Text("이용약관")
            Text("개인정보처리방침")
            Text("오류신고")
            Text("App version \(Self.appVersion)")
        }
        .font(Font.Pretendard.caption3)
        .foregroundStyle(Color.textSecondary)
        .frame(maxWidth: .infinity)
    }
    
    /// Info.plist의 버전 (MARKETING_VERSION)
    private static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-"
    }
    
    // MARK: - 화면 이동
    
    @ViewBuilder
    private func destination(for route: Route) -> some View {
        switch route {
        case .settings:
            SettingsView(
                viewModel: SettingsViewModel(userId: session.currentUser?.id ?? "", services: session.services)
            )
        case .wishlist, .reviews:
            // TODO: Step 4 - 위시리스트 / 리뷰 전체보기
            ContentUnavailableView("준비 중이에요", systemImage: "hammer")
        }
    }
    
    // MARK: - 토스트
    
    @ViewBuilder
    private var feedbackOverlay: some View {
        if let feedback = viewModel.feedback {
            BookcaseFeedbackView(message: feedback.message)
                .padding(.bottom, Layout.feedbackBottomPadding)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
    
    /// 토스트가 뜨고 2초 뒤 자동으로 닫기
    private func dismissFeedbackAfterDelay() async {
        guard let feedback = viewModel.feedback else { return }
        do {
            try await Task.sleep(for: .seconds(Layout.feedbackDisplayDuration))
        } catch {
            return // 새 토스트가 떠서 이전 대기가 취소됨
        }
        viewModel.dismissFeedback(id: feedback.id)
    }
}

private extension MyPageView {
    enum Layout {
        static let horizontalPadding: CGFloat = 32
        static let verticalPadding: CGFloat = 32
        /// 타이틀 · 프로필 · 위시리스트 · 리뷰 사이
        static let sectionSpacing: CGFloat = 32
        /// 섹션 제목과 내용 사이
        static let sectionHeaderSpacing: CGFloat = 12
        static let displayTracking: CGFloat = -0.56
        static let profileSpacing: CGFloat = 10
        static let penIconSize: CGFloat = 20
        static let bookSpacing: CGFloat = 16
        /// 위시리스트 책 카드(.wishlist) 높이
        static let wishlistHeight: CGFloat = 201
        static let reviewSpacing: CGFloat = 16
        static let reviewColumns = [
            GridItem(.flexible(), spacing: reviewSpacing, alignment: .top),
            GridItem(.flexible(), spacing: reviewSpacing, alignment: .top)
        ]
        static let footerSpacing: CGFloat = 20
        static let stateMinimumHeight: CGFloat = 300
        static let feedbackBottomPadding: CGFloat = 12
        static let feedbackDisplayDuration: Double = 2
        static let feedbackAnimationDuration: Double = 0.2
    }
}

#Preview("데이터 있음") {
    let session = SessionStore(services: .mock)
    NavigationStack {
        MyPageView(viewModel: MyPageViewModel(userId: "user-1", services: session.services))
    }
    .environment(session)
}

#Preview("비어 있음") {
    // user-2: 위시리스트, 리뷰 모두 없음
    let session = SessionStore(services: .mock)
    NavigationStack {
        MyPageView(viewModel: MyPageViewModel(userId: "user-2", services: session.services))
    }
    .environment(session)
}
