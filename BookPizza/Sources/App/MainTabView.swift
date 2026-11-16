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
    var reduceMotion = false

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
            reduceMotion
                ? .easeInOut(duration: Layout.reducedAnimationDuration)
                : .easeOut(duration: Layout.animationDuration)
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
            reduceMotion
                ? .easeInOut(duration: Layout.reducedAnimationDuration)
                : .easeIn(duration: Layout.animationDuration),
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
        static let reducedAnimationDuration: Double = 0.15
    }
}

/// 앱 메인 탭 화면. 탭마다 NavigationStack을 따로 둬서 탭을 오가도 각 탭의 화면 이동 상태가 유지된다.
struct MainTabView: View {
    @Environment(SessionStore.self) private var session
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverEnabled
    @Environment(\.voiceOverLocalization) private var voiceOver

    @State private var roomJoinPushRouter = DiscussionPushService.shared.roomJoinRouter
    @State private var selectedTab: AppTab = .home

    /// 책 상세 화면의 최상위 오버레이 상태
    @State private var bookDetailOverlay = BookDetailOverlayCoordinator()

    /// 교환독서 탭 밖에서 열기를 요청한 방
    @State private var requestedRoomID: Room.ID?
    /// 교환독서 탭 밖에서 열기를 요청한 대화 (알림 버튼에서 대화 알림을 눌렀을 때)
    @State private var requestedDiscussion: RoomDiscussionRequest?

    /// Guest 화면에서 요청한 로그인 시작 화면의 표시 여부
    @State private var showsAuthentication = false

    /// 로그인 사용자의 앱 안 알림함 (홈·교환독서 탭이 같이 씀). 게스트면 nil
    @State private var notificationInbox: NotificationInbox?

    /// 알림 구독이 끊겼을 때 "다시 시도"로 바꿔서 구독을 다시 시작
    @State private var notificationRetryID = UUID()

    /// 로그인 사용자가 참여한 방 목록 (홈·교환독서 탭이 같이 씀). 게스트면 nil
    @State private var roomStore: RoomStore?

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab(value: AppTab.home) {
                if let currentUser = session.currentUser {
                    HomeNavigationView(
                        viewModel: HomeViewModel(),
                        userId: currentUser.id,
                        currentUser: currentUser,
                        services: session.services,
                        isActive: selectedTab == .home && bookDetailOverlay.content == nil
                    )
                } else {
                    NavigationStack {
                        GuestHomeView(services: session.services, isActive: selectedTab == .home && bookDetailOverlay.content == nil)
                    }
                    .notificationBellOverlay()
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
                        requestedRoomID: $requestedRoomID,
                        requestedDiscussion: $requestedDiscussion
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
                // iPad 알림 버튼 (탭 바 줄 오른쪽 끝)
                // - 투명한 내비게이션 바에 덮이지 않게 NavigationStack 바깥에 겹쳐 그린다
                // - 책장은 화면을 밀어 넣지 않고(상세는 전체 화면으로 덮음) 늘 첫 화면이라 항상 보인다
                .notificationBellOverlay()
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
        .accessibilityHidden(bookDetailOverlay.content != nil)
        // 시스템 TabBar보다 상위 계층에 책 상세 화면 배치
        .overlay {
            bookDetailOverlayView
        }
        .onChange(of: reduceMotion, initial: true) { _, reduceMotion in
            // 열기·닫기 효과와 표시 위치가 같은 설정을 쓰도록, 설정 변경 자체는 애니메이션하지 않는다.
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                bookDetailOverlay.reduceMotion = reduceMotion
            }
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
        // 홈·교환독서 탭이 @Environment(RoomStore.self)로 같은 방 목록을 쓴다
        .environment(roomStore)
        // 로그인한 계정이 정해지면 방 저장소를 만든다 (조회는 각 탭이 처음 보일 때 시작)
        // 화면이 처음 나타날 때 한 번 실행되고, 그 뒤로는 값이 바뀔 때마다 실행 됨.
        // 알람함은 Task인데 방 저장소는 onChange인 이유:
        // 알림은 만든 뒤 계속 구독해야 해서 오래 살아있는 task가 필요한데, 방 저장소는 만들기만 하면 되고, 실제 조회는 각 탭이 처음 보일 때 시작함. 그래서 간단한 onChange로 충분
        .onChange(of: session.currentUser?.id, initial: true) { _, userId in
            makeRoomStore(for: userId)
        }
        // 새 입장 알림이 오면 그 방만 저장소에서 다시 불러온다 (홈·교환독서 카드가 같이 바뀜, 탭마다 따로 부르지 않음)
        // .task(id:)가 아니라 onChange + Task인 이유: .task(id:)는 id가 바뀌면 이전 작업을 취소해서,
        // 서로 다른 방의 입장 알림이 연달아 오면 첫 번째 방 갱신이 취소될 수 있다. 이벤트마다 따로 실행되게 한다
        .onChange(of: notificationInbox?.latestRoomJoinedEvent) { _, event in
            guard let event, let roomStore else { return }
            Task {
                // 실패하면 다음 새로고침 때 반영되므로 조용히 넘어간다
                for roomId in event.roomIDs {
                    try? await roomStore.reloadRoom(roomId)
                }
            }
        }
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
        // 알림 버튼에서 알림을 눌렀을 때 기본 이동: 교환독서 탭에서 방·대화를 연다 (홈 탭은 자기 화면 안에서 열도록 덮어씀)
        .environment(
            \.openNotification,
            OpenNotificationAction { destination in
                openNotificationDestination(destination)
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
                        .accessibilityLabel(voiceOver("auth.login.close", "로그인 닫기"))
                    }
                }
            }
        }
        // 앱 시작 때 책 목록과 표지를 미리 받아 둔다 → 책장 탭을 처음 열 때 기다리지 않음
        // 실패해도 각 화면이 열릴 때 다시 조회하므로 결과는 무시한다
        .task {
            guard let books = try? await session.services.book.fetchBooks() else { return }
            await BookCoverImageCache.shared.prefetch(books.compactMap(BookCoverView.coverURL(for:)))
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
                            y: bookDetailOverlay.reduceMotion || bookDetailOverlay.isSheetVisible
                                ? 0
                                : geometry.size.height
                        )
                        .opacity(
                            !bookDetailOverlay.reduceMotion || bookDetailOverlay.isSheetVisible
                                ? 1
                                : 0
                        )
                        .allowsHitTesting(bookDetailOverlay.isSheetVisible && !bookDetailOverlay.isDismissing)
                        .accessibilityHidden(!bookDetailOverlay.isSheetVisible || bookDetailOverlay.isDismissing)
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

    /// 로그인 사용자의 방 저장소를 만든다. 게스트면 비운다
    /// 로그인한 계정이 있으면 RoomStore를 만들고, 게스트면 nil로 비운다. 같은 계정이면 다시 만들지 않음
    /// - MainTabView는 계정마다 새로 만들어지므로(RootView의 .id(user.id)) 보통 한 번만 실행된다
    private func makeRoomStore(for userId: String?) {
        guard let userId else {
            roomStore = nil
            return
        }

        guard roomStore?.userId != userId else { return }

        let services = session.services

        roomStore = RoomStore(
            userId: userId,
            loader: RoomDetailLoader(
                // 저장소가 쓸 것. 여기서 한 번만 만들어서 넣음
                userId: userId,
                roomService: services.room,
                bookService: services.book,
                userService: services.user,
                reviewService: services.review
            )
        )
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

    /// 알림의 갈 곳을 교환독서 탭에서 연다
    /// - 입장 알림: 방 상세 / 대화·댓글 알림: 방 상세를 열고 그 위에 읽기 화면을 띄워 대화를 연다
    private func openNotificationDestination(_ destination: HomeNotificationDestination) {
        switch destination {
        case let .room(roomId):
            openRoom(roomId)
        case let .discussion(roomId, discussionId, page):
            requestedDiscussion = RoomDiscussionRequest(
                roomID: roomId,
                target: ReadingDiscussionTarget(discussionID: discussionId, page: page)
            )
            selectedTab = .exchange
        }
    }

    /// 텍스트는 숨기고 VoiceOver에는 탭 이름을 전달한다.
    private func tabLabel(_ tab: AppTab) -> some View {
        tab.icon(isSelected: selectedTab == tab)
            .accessibilityLabel(tab.accessibilityTitle(isVoiceOverEnabled: isVoiceOverEnabled))
    }

}

#Preview {
    MainTabView()
        .environment(SessionStore(services: .mock))
}
