//
//  RoomDetailView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/15/26.
//

import SwiftUI

/// 교환독서 방 상세. 표시 정보와 화면 이동 동작을 외부에서 주입받는다.
struct RoomDetailView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var viewModel: RoomDetailViewModel
    @State private var selectedBookDetail: BookDetailSelection?
    @State private var selectedReview: ReviewPresentation?
    @State private var showsMissingUserAlert = false
    @State private var showsSettings = false
    @Environment(\.services) private var services
    @Environment(BookDetailOverlayCoordinator.self) private var detailOverlay
    /// 교환독서 가로 분할의 오른쪽 방 상세면 설정 버튼 옆에 알림 버튼 (.notificationBellInHeader())
    @Environment(\.showsNotificationBellInHeader) private var showsNotificationBell

    private let coverAssetName: String?
    private let onReadBook: (String) -> Void
    private let onOpenAllDiscussions: (String) -> Void
    private let onOpenDiscussion: (String, Int) -> Void
    private let onRoomNameChanged: (String, String) -> Void
    private let onCharacterChanged: (String, String, RoomCardCharacter) -> Void
    private let onRoomLeft: (String) -> Void
    /// 당겨서 새로고침. nil이면(프리뷰처럼 직접 넣은 상세) 새로고침을 붙이지 않는다
    private let onRefresh: (() async -> Void)?

    init(
        viewModel: RoomDetailViewModel,
        coverAssetName: String? = nil,
        onReadBook: @escaping (String) -> Void,
        onOpenAllDiscussions: @escaping (String) -> Void,
        onOpenDiscussion: @escaping (String, Int) -> Void,
        onRoomNameChanged: @escaping (String, String) -> Void = { _, _ in },
        onCharacterChanged: @escaping (String, String, RoomCardCharacter) -> Void = { _, _, _ in },
        onRoomLeft: @escaping (String) -> Void,
        onRefresh: (() async -> Void)? = nil
    ) {
        _viewModel = State(initialValue: viewModel)
        self.coverAssetName = coverAssetName
        self.onReadBook = onReadBook
        self.onOpenAllDiscussions = onOpenAllDiscussions
        self.onOpenDiscussion = onOpenDiscussion
        self.onRoomNameChanged = onRoomNameChanged
        self.onCharacterChanged = onCharacterChanged
        self.onRoomLeft = onRoomLeft
        self.onRefresh = onRefresh
    }

    var body: some View {
        AppLayoutReader { layout in
            let contentWidth = max(0, layout.width - layout.horizontalPadding * 2)

            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    RoomDetailHeaderView(
                        data: viewModel.detail,
                        readingIllustrationStage: viewModel.readingIllustrationStage,
                        myProgress: viewModel.myProgress,
                        availableWidth: contentWidth,
                        readingPeriodText: viewModel.readingPeriodText,
                        readingPeriodAccessibilityText: viewModel.readingPeriodAccessibilityText(using: voiceOver),
                        readButtonTitle: viewModel.readButtonTitle,
                        isMyReadingFinished: viewModel.isMyReadingFinished,
                        isRoomFinished: viewModel.isRoomFinished,
                        showsReviewButton: viewModel.showsReviewButton,
                        coverAssetName: coverAssetName,
                        onReadBook: { onReadBook(viewModel.detail.id) },
                        onOpenBook: openBookDetail,
                        onWriteReview: openReview
                    )

                    supplementarySections(availableWidth: contentWidth, usesCompactLayout: layout.usesCompactLayout)
                }
                .padding(.horizontal, layout.horizontalPadding)
                .padding(.vertical, 32)
                .frame(width: layout.width, alignment: .topLeading)
            }
            .refreshable(ifAvailable: onRefresh)
        }
        .background(Color.surfaceCanvas.ignoresSafeArea())
        .navigationTitle("")
        // 뒤로가기·설정 버튼을 본문 좌우 여백에 맞춘 상단 줄 (가로 분할의 오른쪽 첫 화면이면 뒤로가기 없음)
        .navigationHeader {
            HStack(spacing: 12) {
                Button { showsSettings = true } label: {
                    Image("gear")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(Color.iconPrimary)
                        .frame(width: 24, height: 24)
                        .navigationHeaderCircle()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(voiceOver("room.settings.title", "방 설정"))
                .accessibilityHint(voiceOver("room.settings.hint", "방 이름, 내 토핑, 초대코드를 확인하거나 방을 나갈 수 있어요"))

                if showsNotificationBell {
                    NotificationBellButton(style: .glassCircle)
                }
            }
        }
        .navigationDestination(isPresented: $showsSettings) {
            RoomSettingsView(
                viewModel: RoomSettingsViewModel(
                    roomId: viewModel.detail.id,
                    roomName: viewModel.detail.name,
                    mode: viewModel.detail.mode,
                    inviteCode: viewModel.detail.inviteCode,
                    myCharacter: viewModel.myMember?.character,
                    roomService: services.room,
                    currentUserId: viewModel.myMember?.userId,
                    participantCount: viewModel.detail.members.count
                ),
                onRoomNameSaved: { roomId, name in
                    viewModel.updateRoomName(roomId: roomId, name: name)
                    onRoomNameChanged(roomId, name)
                },
                onCharacterSaved: { roomId, userId, character in
                    viewModel.updateCharacter(roomId: roomId, userId: userId, character: character)
                    onCharacterChanged(roomId, userId, character)
                },
                onRoomLeft: onRoomLeft
            )
        }
        .fullScreenCover(item: $selectedReview) { selection in
            BookReviewView(
                viewModel: selection.viewModel,
                toppings: selection.toppings,
                onComplete: { review in
                    viewModel.applyReview(review)
                    selectedReview = nil
                },
                onLater: { selectedReview = nil }
            )
        }
        // 서비스 상세는 Loader의 첫 조회·복귀 갱신에 리뷰가 포함된다. 직접 주입된 상세만 따로 갱신한다.
        .task {
            if onRefresh == nil { await viewModel.refreshReviews(using: services.review) }
        }
        // 방 상세에 들어오면 이어읽기에 쓸 EPUB을 미리 받는다 (책 정보는 미리 불러온 목록을 먼저 사용)
        .task(id: viewModel.detail.bookId) {
            let bookId = viewModel.detail.bookId
            var book = try? await services.book.fetchBooks().first { $0.id == bookId }
            if book == nil { book = try? await services.book.fetchBook(id: bookId) }
            guard let book else { return }
            await EPUBPrefetcher.prefetch(book, using: services.bookDocument)
        }
        .alert("사용자 정보를 확인할 수 없어요.", isPresented: $showsMissingUserAlert) {
            Button("확인", role: .cancel) {}
        } message: {
            Text("방 정보를 다시 불러온 뒤 시도해 주세요.")
        }
    }

    private func supplementarySections(availableWidth: CGFloat, usesCompactLayout: Bool) -> some View {
        // 접근성 글자 크기에서는 왼쪽 칸(312)이 너무 좁아 이름·진도가 한 글자씩 끊겨서 위아래로 쌓는다
        let showsColumns = availableWidth >= 600 && !dynamicTypeSize.isAccessibilitySize
        // iPhone은 카드 사이를 좁게(8), 그 외 세로 배치는 16 (Figma)
        let stackSpacing: CGFloat = usesCompactLayout ? 8 : 16
        let layout = showsColumns
            ? AnyLayout(HStackLayout(alignment: .top, spacing: 16))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: stackSpacing))

        return layout {
            // 진도율 → 참여자를 왼쪽 열(세로 배치에서는 위쪽)에 묶는다
            VStack(alignment: .leading, spacing: showsColumns ? 20 : stackSpacing) {
                if viewModel.showsProgress {
                    RoomProgressSectionView(
                        roomId: viewModel.detail.id,
                        members: viewModel.detail.members,
                        overallProgress: viewModel.overallProgress,
                        myProgress: viewModel.myProgress,
                        myCharacter: viewModel.myMember?.character
                    )
                }

                RoomParticipantsView(
                    roomId: viewModel.detail.id,
                    members: viewModel.detail.members,
                    myMemberId: viewModel.detail.myMemberId,
                    progressForMember: { viewModel.progress(for: $0) },
                    readingPeriodText: usesCompactLayout ? viewModel.readingPeriodText : nil,
                    readingPeriodAccessibilityText: viewModel.readingPeriodAccessibilityText(using: voiceOver)
                )
            }
            .frame(maxWidth: showsColumns ? Layout.leadingColumnWidth : .infinity, alignment: .leading)

            RoomDiscussionsView(
                discussions: viewModel.discussionPreviews,
                // TODO: 대화의 장 전체보기·상세 화면이 준비되면 호출하는 쪽에서 연결한다.
                onOpenAllDiscussions: { onOpenAllDiscussions(viewModel.detail.id) },
                onOpenDiscussion: { onOpenDiscussion($0.id, $0.page) }
            )
        }
    }

    private enum Layout {
        /// iPad 왼쪽 열 폭. 남은 폭은 대화의 장이 쓴다 (Figma 312)
        static let leadingColumnWidth: CGFloat = 312
    }

    private struct BookDetailSelection: Identifiable {
        let id: Book.ID
        let userID: AppUser.ID
    }

    private struct ReviewPresentation: Identifiable {
        let id = UUID()
        let viewModel: BookReviewViewModel
        let toppings: [RoomCardCharacter]
    }

    private func openReview() {
        guard viewModel.showsReviewButton else { return }
        guard let userId = viewModel.myMember?.userId, !userId.isEmpty else {
            showsMissingUserAlert = true
            return
        }
        // 환경으로 전달된 같은 Mock 저장소를 사용한다. 실제 Service 연결은 팀 합의 후 진행한다.
        selectedReview = ReviewPresentation(
            viewModel: BookReviewViewModel(
                roomId: viewModel.detail.id, bookId: viewModel.detail.bookId, userId: userId,
                roomService: services.room, reviewService: services.review,
                userService: services.user
            ),
            toppings: viewModel.detail.members.compactMap(\.character)
        )
    }

    private func openBookDetail() {
        // TODO: 방 Service 연결 시 로그인 사용자에 해당하는 myMemberId를 주입한다.
        guard let userID = viewModel.myMember?.userId, !userID.isEmpty else {
            showsMissingUserAlert = true
            return
        }
        // 커버는 애니메이션 없이 열고, 시트만 BookDetailCoverContainer가 올린다
        let selection = BookDetailSelection(id: viewModel.detail.bookId, userID: userID)
        selectedBookDetail = selection

        detailOverlay.present {
            RoomBookDetailView(
                bookID: selection.id,
                userID: selection.userID,
                services: services,
                onClose: detailOverlay.dismiss
            )
        } onDismissCompleted: {
            selectedBookDetail = nil
        }
    }
}

private struct RoomDetailPreview: View {
    @State private var scenario = RoomDetailPreviewData.Scenario.reading
    @State private var viewModel = RoomDetailViewModel(detail: RoomDetailPreviewData.reading)
    @State private var showsEmptyDiscussions = false
    @State private var services = RoomListPreviewData.makeServices(for: RoomDetailPreviewData.reading)
    @State private var didLeaveRoom = false

    init() {
        RoomPreviewFonts.registerIfNeeded()
    }

    var body: some View {
        VStack(spacing: 0) {
            NavigationStack {
                if didLeaveRoom {
                    Text("나가기 완료 · Preview")
                        .font(Font.Pretendard.title2)
                } else {
                    RoomDetailView(
                        viewModel: viewModel,
                        coverAssetName: RoomDetailPreviewData.readingCoverAssetName,
                        onReadBook: { _ in },
                        onOpenAllDiscussions: { _ in },
                        onOpenDiscussion: { _, _ in },
                        onRoomLeft: { _ in didLeaveRoom = true }
                    )
                }
            }

            // 실제 화면 밖에 두는 Preview 전용 상태 선택 메뉴.
            HStack(spacing: 20) {
                Menu {
                    Picker("Preview 상태", selection: $scenario) {
                        ForEach(RoomDetailPreviewData.Scenario.allCases) { scenario in
                            Text(scenario.rawValue).tag(scenario)
                        }
                    }
                } label: {
                    Text("Preview 상태: \(scenario.rawValue)")
                }

                Toggle("대화 없는 상태", isOn: $showsEmptyDiscussions)
                    .fixedSize()

                if didLeaveRoom {
                    Button("Preview 초기화") {
                        let detail = RoomDetailPreviewData.detail(
                            for: scenario,
                            discussions: showsEmptyDiscussions ? [] : nil
                        )
                        services = RoomListPreviewData.makeServices(for: detail)
                        viewModel.updateDetail(detail)
                        didLeaveRoom = false
                    }
                }
            }
            .font(Font.Pretendard.caption)
            .padding(12)
        }
        .onChange(of: scenario) { _, _ in updatePreview() }
        .onChange(of: showsEmptyDiscussions) { _, _ in updatePreview() }
        .environment(\.services, services)
        .environment(BookDetailOverlayCoordinator())
    }

    private func updatePreview() {
        var detail = RoomDetailPreviewData.detail(
            for: scenario,
            discussions: showsEmptyDiscussions ? [] : nil
        )
        // Preview 상태를 바꿔도 이미 저장한 방 이름·토핑은 유지한다.
        detail.name = viewModel.detail.name
        for index in detail.members.indices {
            if let previous = viewModel.detail.members.first(where: { $0.userId == detail.members[index].userId }) {
                detail.members[index].character = previous.character
            }
        }
        viewModel.updateDetail(detail)
        services = RoomListPreviewData.makeServices(for: detail)
    }
}

#Preview("방 상세 · 세로", traits: .portrait) {
    RoomDetailPreview()
}

#Preview("방 상세 · 가로", traits: .landscapeRight) {
    RoomDetailPreview()
}

private extension View {
    /// 새로고침 동작이 있을 때만 당겨서 새로고침을 붙인다 (nil이면 스피너도 나오지 않음)
    // @ViewBuilder + if let: 조건에 따라 modifier를 붙이거나 안 붙이는 흔한 방법
    @ViewBuilder
    func refreshable(ifAvailable action: (() async -> Void)?) -> some View {
        if let action {
            refreshable {
                // 새로고침 중 화면이 다시 그려지면 SwiftUI가 이 작업을 취소해 로딩이 중간에 끊긴다.
                // 별도 Task는 취소를 이어받지 않으므로 끝까지 불러오고, 그동안 스피너도 유지된다. (HomeView와 같은 방식)
                await Task { await action() }.value
            }
        } else {
            self
        }
    }
}
