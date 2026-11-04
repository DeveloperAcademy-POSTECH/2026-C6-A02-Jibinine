//
//  MainTabView.swift
//  BookPizza
//
//  Created by kosoobin on 10/6/26.
//

import SwiftUI

/// 책 상세 화면의 최상위 오버레이 표시와 종료를 관리한다.
@MainActor
@Observable
final class BookDetailOverlayCoordinator {
    var content: AnyView?
    var isSheetVisible = false

    private(set) var isDismissing = false
    private var onDismissCompleted: (() -> Void)?
    private var presentationID = UUID()

    /// 배경과 상세 콘텐츠를 구성한 뒤 시트 등장 애니메이션 시작
    func present<Content: View>(
        @ViewBuilder content: () -> Content,
        onDismissCompleted: @escaping () -> Void
    ) {
        guard self.content == nil else { return }

        presentationID = UUID()
        self.onDismissCompleted = onDismissCompleted
        isDismissing = false

        var transaction = Transaction()
        transaction.disablesAnimations = true

        withTransaction(transaction) {
            self.content = AnyView(content())
            isSheetVisible = false
        }
    }

    /// 상세 콘텐츠가 화면에 배치된 후 등장 애니메이션 시작
    func beginPresentation() {
        guard content != nil else { return }
        guard !isSheetVisible else { return }
        guard !isDismissing else { return }

        withAnimation(
            .easeOut(duration: Layout.animationDuration)
        ) {
            isSheetVisible = true
        }
    }

    /// 상세 콘텐츠 종료 애니메이션 시작
    func dismiss() {
        guard content != nil else { return }
        guard !isDismissing else { return }

        isDismissing = true
        let id = presentationID

        withAnimation(
            .easeIn(duration: Layout.animationDuration),
            completionCriteria: .removed
        ) {
            isSheetVisible = false
        } completion: {
            guard self.presentationID == id else { return }
            self.finishDismissal()
        }
    }

    /// 상세 콘텐츠 종료 후 배경 제거 및 후속 화면 전환
    private func finishDismissal() {
        guard isDismissing else { return }

        let completion = onDismissCompleted
        onDismissCompleted = nil

        var transaction = Transaction()
        transaction.disablesAnimations = true

        withTransaction(transaction) {
            content = nil
            isSheetVisible = false
            isDismissing = false
        }

        completion?()
    }

    enum Layout {
        static let animationDuration: Double = 0.35
    }
}

/// 앱 메인 탭 화면. 탭마다 NavigationStack을 따로 둬서 탭을 오가도 각 탭의 화면 이동 상태가 유지된다.
struct MainTabView: View {
    @Environment(SessionStore.self) private var session
    @Environment(\.scenePhase) private var scenePhase

    @State private var roomJoinPushRouter = DiscussionPushService.shared.roomJoinRouter
    @State private var selectedTab: AppTab = .home

    /// 책 상세 화면의 최상위 오버레이 상태
    @State private var bookDetailOverlay = BookDetailOverlayCoordinator()

    /// 교환독서 탭 밖에서 열기를 요청한 방
    @State private var requestedRoomID: Room.ID?

    /// Guest 화면에서 요청한 로그인 시작 화면의 표시 여부
    @State private var showsAuthentication = false

    /// 로그인 사용자의 앱 안 알림함 (홈·교환독서 탭이 같이 씀). 게스트면 nil
    @State private var notificationInbox: NotificationInbox?

    /// 알림 구독이 끊겼을 때 "다시 시도"로 바꿔서 구독을 다시 시작
    @State private var notificationRetryID = UUID()

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab(value: AppTab.home) {
                if let currentUser = session.currentUser {
                    HomeNavigationView(
                        viewModel: HomeViewModel(),
                        userId: currentUser.id,
                        services: session.services
                    )
                } else {
                    NavigationStack {
                        GuestHomeView(bookService: session.services.book)
                    }
                }
            } label: {
                tabLabel(.home)
            }

            Tab(value: AppTab.exchange) {
                if let currentUser = session.currentUser {
                    RoomNavigationView(
                        listViewModel: RoomListViewModel(),
                        userId: currentUser.id,
                        services: session.services,
                        requestedRoomID: $requestedRoomID
                    )
                } else {
                    NavigationStack {
                        GuestRoomView()
                    }
                }
            } label: {
                tabLabel(.exchange)
            }

            Tab(value: AppTab.bookcase) {
                // iPadOS 18의 TabView 안에서 외부 path를 바인딩하면 한 번의 탭이 두 번 push될 수 있다.
                // 이 탭은 프로그래밍 방식 경로 제어가 필요하지 않아 시스템이 경로를 관리하게 둔다.
                NavigationStack {
                    if let currentUser = session.currentUser {
                        BookcaseView(
                            userID: currentUser.id,
                            services: session.services,
                            isActive: selectedTab == .bookcase
                        )
                    } else {
                        BookcaseView(
                            services: session.services,
                            isActive: selectedTab == .bookcase
                        )
                    }
                }
            } label: {
                tabLabel(.bookcase)
            }

            Tab(value: AppTab.myPage) {
                if let currentUser = session.currentUser {
                    MyPageView(
                        viewModel: MyPageViewModel(
                            userId: currentUser.id,
                            services: session.services
                        ),
                        isActive: selectedTab == .myPage
                    )
                } else {
                    NavigationStack {
                        GuestMyPageView()
                    }
                }
            } label: {
                tabLabel(.myPage)
            }
        }
        // 하위 책장 화면에서 최상위 상세 오버레이를 요청할 수 있도록 전달
        .environment(bookDetailOverlay)
        // 시스템 TabBar보다 상위 계층에 책 상세 화면 배치
        .overlay {
            bookDetailOverlayView
        }
        .onAppear {
            PerformanceSignpost.loadingEvent(
                "MainTabAppeared",
                detail: "selected=\(selectedTab.title)"
            )
        }
        .onChange(of: selectedTab) { _, tab in
            PerformanceSignpost.loadingEvent(
                "TabSelected",
                detail: "selected=\(tab.title)"
            )
        }
        // 홈·교환독서 탭이 @Environment(NotificationInbox.self)로 같은 알림함을 쓴다
        .environment(notificationInbox)
        // 로그인 동안 알림함을 한 번만 구독한다 (탭을 옮겨도 끊기지 않음)
        .task(id: "\(session.currentUser?.id ?? "")#\(notificationRetryID)") {
            await observeNotifications()
        }
        .alert(
            "알림",
            isPresented: Binding(
                get: {
                    notificationInbox?.loadErrorMessage != nil
                },
                set: {
                    if !$0 {
                        notificationInbox?.loadErrorMessage = nil
                    }
                }
            )
        ) {
            Button("다시 시도") {
                notificationRetryID = UUID()
            }

            Button("확인", role: .cancel) {}
        } message: {
            Text(notificationInbox?.loadErrorMessage ?? "")
        }
        // 하위 화면에서 @Environment(\.selectTab)으로 탭을 바꿀 수 있게 내려줌
        .environment(
            \.selectTab,
            SelectTabAction { tab in
                selectedTab = tab
            }
        )
        .environment(
            \.openRoom,
            OpenRoomAction { roomID in
                openRoom(roomID)
            }
        )
        .environment(
            \.requestAuthentication,
            RequestAuthenticationAction {
                showsAuthentication = true
            }
        )
        .fullScreenCover(isPresented: $showsAuthentication) {
            NavigationStack {
                LoginView(
                    viewModel: LoginViewModel(
                        authService: session.services.auth
                    )
                )
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button {
                            showsAuthentication = false
                        } label: {
                            Image(systemName: "xmark")
                        }
                        .accessibilityLabel("로그인 닫기")
                    }
                }
            }
        }
        // 로그인 완료 후 메인 탭이 생기거나, 작성·읽기 화면을 닫았을 때도 대기 요청을 처리한다.
        .task(
            id: scenePhase == .active && !roomJoinPushRouter.isDeferred
                ? roomJoinPushRouter.pendingRequest?.id
                : nil
        ) {
            guard scenePhase == .active,
                  !roomJoinPushRouter.isDeferred,
                  roomJoinPushRouter.pendingRequest != nil,
                  let userId = session.currentUser?.id
            else {
                return
            }

            if let roomID = await roomJoinPushRouter.openRoom(
                userId: userId,
                using: FirestoreHomeNotificationService()
            ) {
                guard session.currentUser?.id == userId,
                      !Task.isCancelled
                else {
                    return
                }

                openRoom(roomID)
            }
        }
        .alert(
            "알림",
            isPresented: Binding(
                get: {
                    roomJoinPushRouter.errorMessage != nil
                },
                set: {
                    if !$0 {
                        roomJoinPushRouter.errorMessage = nil
                    }
                }
            )
        ) {
            Button("확인", role: .cancel) {
                roomJoinPushRouter.errorMessage = nil
            }
        } message: {
            Text(roomJoinPushRouter.errorMessage ?? "")
        }
    }

    /// Scrim과 상세 콘텐츠를 독립적인 레이어로 표시
    @ViewBuilder
    private var bookDetailOverlayView: some View {
        if let content = bookDetailOverlay.content {
            GeometryReader { geometry in
                ZStack(alignment: .bottom) {
                    // Scrim은 애니메이션 없이 즉시 표시
                    Color.overlayScrim
                        .ignoresSafeArea()
                        .contentShape(.rect)
                        .onTapGesture {
                            bookDetailOverlay.dismiss()
                        }
                        .accessibilityHidden(true)

                    // 상세 콘텐츠에만 등장·퇴장 애니메이션 적용
                    content
                        .frame(
                            width: geometry.size.width,
                            height: geometry.size.height
                        )
                        .offset(
                            y: bookDetailOverlay.isSheetVisible
                                ? 0
                                : geometry.size.height
                        )
                }
                .frame(
                    width: geometry.size.width,
                    height: geometry.size.height
                )
                // 상세 화면이 나타나면 등장 애니메이션 시작
                .onAppear {
                    bookDetailOverlay.beginPresentation()
                }
            }
            .ignoresSafeArea()
            .zIndex(1)
        }
    }

    /// 로그인 사용자의 알림함을 만들고 구독한다. 게스트면 알림함을 비운다
    /// - task가 취소되면(로그아웃, 다시 시도) 구독도 함께 끝난다
    private func observeNotifications() async {
        guard let userId = session.currentUser?.id else {
            notificationInbox = nil
            return
        }

        // "다시 시도"일 때는 같은 알림함을 그대로 쓰고 구독만 다시 시작
        let inbox: NotificationInbox

        if let current = notificationInbox,
           current.userId == userId {
            inbox = current
        } else {
            inbox = NotificationInbox(
                userId: userId,
                service: FirestoreHomeNotificationService()
            )
            notificationInbox = inbox
        }

        await inbox.observe()
    }

    private func openRoom(_ roomID: Room.ID) {
        requestedRoomID = roomID
        selectedTab = .exchange
    }

    /// 탭바에 들어가는 아이콘 (텍스트 없이 아이콘만, VoiceOver는 title로 읽음)
    private func tabLabel(_ tab: AppTab) -> some View {
        tab.icon(isSelected: selectedTab == tab)
            .accessibilityLabel(tab.title)
    }
}

#Preview {
    MainTabView()
        .environment(SessionStore(services: .mock))
}
