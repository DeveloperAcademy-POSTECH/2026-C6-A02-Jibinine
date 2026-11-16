//
//  ReadingDestinationView.swift
//  BookPizza
//
//  Created by kosoobin on 10/20/26.
//

import Accessibility
import SwiftUI

/// 읽기 화면을 열면서 펼칠 대화 (대화의 장 전체보기 → 카드 선택)
struct ReadingDiscussionTarget: Hashable {
    let discussionID: String
    /// 대화가 있는 쪽 (EPUB 쪽수, Discussion.page)
    let page: Int
}

/// "책 읽기" 목적지. 방 ID로 방·책·내 참여 정보를 불러온 뒤 ReadingView를 띄운다.
/// - 홈의 내비게이션 목적지와 교환독서의 전체 화면에서 재사용한다.
/// - 진도 저장은 ReadingView가 뒤로 갈 때 직접 한다 (Environment의 services 사용)
struct ReadingDestinationView: View {
    /// ReadingView에 넘길 준비된 데이터
    private struct Content {
        let book: Book
        let participant: Participant
        let room: Room
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// 로딩 중 뒤로 버튼 배율: 읽기 화면 툴바의 뒤로 버튼과 같은 크기 규칙 (글자 크기 상한 xxxLarge)
    /// 로딩 중 뒤로가기 줄의 너비 (iPad 좁은 창이면 좌우 여백을 줄인다)
    @State private var loadingHeaderWidth: CGFloat = .infinity

    private var backButtonScale: CGFloat {
        min(dynamicTypeSize, ReadingToolbar.maximumDynamicTypeSize).bodyScale
    }
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverEnabled
    @StateObject private var epubLoader = EPUBDocumentLoader()
    @State private var content: Content?
    @State private var errorResource: LocalizedStringResource?
    private var errorMessage: String? {
        errorResource.map { VoiceOverLocalization(isVoiceOverEnabled: false)($0) }
    }
    @State private var hasAnnouncedOpening = false
    @State private var hasFinishedInitialLoading = false
    @AccessibilityFocusState(for: .voiceOver) private var isErrorFocused: Bool

    private let roomId: String
    private let userId: String
    private let services: AppServices
    private let openingDiscussion: ReadingDiscussionTarget?
    private let onReadingCompleted: (() -> Void)?

    private var isOpeningBook: Bool {
        errorMessage == nil && epubLoader.errorMessage == nil && !hasFinishedInitialLoading
    }

    private var shouldAnnounceOpening: Bool {
        isOpeningBook && isVoiceOverEnabled && scenePhase == .active && !hasAnnouncedOpening
    }

    init(
        roomId: String,
        userId: String,
        services: AppServices,
        openingDiscussion: ReadingDiscussionTarget? = nil,
        onReadingCompleted: (() -> Void)? = nil
    ) {
        self.roomId = roomId
        self.userId = userId
        self.services = services
        self.openingDiscussion = openingDiscussion
        self.onReadingCompleted = onReadingCompleted
    }

    var body: some View {
        Group {
            if let content {
                ReadingView(
                    book: content.book,
                    participant: content.participant,
                    epubLoader: epubLoader,
                    room: content.room,
                    openingDiscussion: openingDiscussion,
                    onInitialLoadingFinished: { hasFinishedInitialLoading = true },
                    onReadingCompleted: onReadingCompleted
                )
                // 읽는 화면 음성 도움말: 책(EPUB)이 다 펼쳐진 뒤에 처음 한 번 안내, 매직 탭으로 다시 듣기
                // (ReadingView 안을 고치지 않고 바깥에서 붙인다)
                .voiceHelp(.reading, isEnabled: hasFinishedInitialLoading && epubLoader.document != nil)
            } else {
                placeholder
            }
        }
        // 방 조회부터 실제 본문 표시까지 같은 안내를 유지한다. 뒤의 WebView는 계속 준비된다.
        .overlay {
            if isOpeningBook {
                VStack(spacing: 0) {
                    loadingBackButton
                    VStack(spacing: 12) {
                        DoughLoadingIndicator(size: .large)
                            .padding(.bottom, 8)
                        Text(ReadingView.openingStatusMessage)
                            .font(Font.Pretendard.headline)
                            .foregroundStyle(Color.textPrimary)
                        Text("잠시만 기다려 주세요.")
                            .font(Font.Pretendard.body)
                            .foregroundStyle(Color.textSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // 중앙 안내가 사라질 때 VoiceOver 초점이 임의의 본문으로 옮겨가지 않게 한다.
                    .accessibilityHidden(true)
                }
                .background(Color.surfaceCanvas.ignoresSafeArea())
            }
        }
        // 로딩 전후 동일하게 시스템 Navigation Bar를 숨긴다.
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .navigationBar)
        .deferRoomJoinPushNavigation()
        .task {
            guard content == nil else { return }
            await load()
        }
        .task(id: shouldAnnounceOpening) {
            await announceOpeningIfNeeded()
        }
        .onChange(of: isOpeningBook) { _, isOpening in
            if !isOpening { hasAnnouncedOpening = false }
        }
    }

    private func announceOpeningIfNeeded() async {
        guard shouldAnnounceOpening else { return }
        // 방 정보 조회와 EPUB 준비를 하나의 대기로 보고, 빠르게 열리는 책은 건너뛴다.
        do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
        guard shouldAnnounceOpening, !Task.isCancelled else { return }
        hasAnnouncedOpening = true
        AccessibilityNotification.Announcement(voiceOver("reading.loading.opening", "책을 불러오고 있어요.")).post()
    }

    private var loadingBackButton: some View {
        HStack {
            Button(action: { dismiss() }) {
                Image(systemName: "chevron.backward")
                    .font(.system(size: 20 * backButtonScale, weight: .medium))
                    .foregroundStyle(Color.iconPrimary)
                    .frame(width: 50 * backButtonScale, height: 50 * backButtonScale)
                    .modifier(ReadingLoadingBackButtonStyle())
            }
            .accessibilityLabel(voiceOver("reading.toolbar.back", "뒤로"))
            // 참여 정보가 도착하기 전에는 1쪽 진입인지 이어읽기인지 아직 알 수 없다.
            .accessibilityHidden(errorMessage == nil)

            Spacer()
        }
        // 책을 연 뒤의 읽기 화면 뒤로가기와 같은 자리
        .padding(.horizontal, ReadingHeaderMetrics.horizontalPadding(width: loadingHeaderWidth))
        .padding(.top, ReadingHeaderMetrics.topPadding)
        .padding(.bottom, 6)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { loadingHeaderWidth = $0 }
    }

    private var placeholder: some View {
        VStack(spacing: 0) {
            loadingBackButton

            VStack(spacing: 24) {
                if let errorMessage {
                    Text(errorMessage)
                        .font(Font.Pretendard.title2)
                        .accessibilityLabel(errorResource.map { voiceOver($0) } ?? errorMessage)
                        .accessibilityFocused($isErrorFocused)
                        .task { isErrorFocused = true }

                    Button("다시 시도") {
                        Task { await load() }
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityLabel(voiceOver("room.list.loading.retry", "다시 시도"))
                }

                if errorMessage != nil {
                    Button("돌아가기") {
                        dismiss()
                    }
                    .font(Font.Pretendard.headline)
                    .accessibilityLabel(voiceOver("reading.loading.return", "돌아가기"))
                }
            }
            .foregroundStyle(Color.textSecondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.surfaceCanvas.ignoresSafeArea())
    }

    /// 방 → (책, 참여자 목록) 순서로 불러온다. 책과 참여자는 서로 상관없어서 동시에 조회
    /// - 책 정보는 앱 시작 때 미리 불러온 목록을 먼저 써서 서버 요청을 줄인다
    /// - 책을 알게 되면 참여자 확인을 기다리지 않고 EPUB 파일부터 받기 시작한다
    private func load() async {
        errorResource = nil

        do {
            let room = try await services.room.fetchRoom(id: roomId)

            async let members = services.room.fetchParticipants(roomId: roomId)
            let loadedBook = try await book(id: room.bookId)

            // 읽기 화면이 열리면 같은 다운로드를 이어서 쓰므로 결과는 기다리지 않는다
            let documentService = services.bookDocument
            Task { _ = try? await documentService.localEPUB(for: loadedBook) }

            let loadedMembers = try await members

            guard let me = loadedMembers.first(where: { $0.userId == userId }) else {
                errorResource = LocalizedStringResource("reading.loading.notParticipant", defaultValue: "참여 중인 방이 아니에요.", table: "VoiceOver")
                return
            }

            content = Content(
                book: loadedBook,
                participant: me,
                room: room
            )
        } catch is CancellationError {
            return
        } catch {
            errorResource = LocalizedStringResource("reading.loading.failed", defaultValue: "책을 불러오지 못했어요.", table: "VoiceOver")
        }
    }

    /// 미리 불러온 책 목록에 있으면 그대로 쓰고, 없으면(숨김 처리된 책 등) 따로 조회한다
    private func book(id: Book.ID) async throws -> Book {
        if let book = try? await services.book.fetchBooks().first(where: { $0.id == id }) {
            return book
        }
        return try await services.book.fetchBook(id: id)
    }
}

/// 로딩 화면의 뒤로가기 버튼에도 iPadOS 26 Liquid Glass를 적용한다.
private struct ReadingLoadingBackButtonStyle: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .glassEffect(.regular.interactive(), in: Circle())
        } else {
            content
        }
    }
}
