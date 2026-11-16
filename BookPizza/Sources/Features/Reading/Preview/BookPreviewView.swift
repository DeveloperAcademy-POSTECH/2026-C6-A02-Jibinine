//
//  BookPreviewView.swift
//  BookPizza
//

import SwiftUI

/// 실제 독서 기록과 분리해 EPUB 본문을 렌더링 기준 최대 8쪽(ReadingPageSequence.previewPageLimit)까지 보여 준다.
struct BookPreviewView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.isDuoDevice) private var isDuoDevice
    @Environment(\.isDuoFolded) private var isDuoFolded
    @Environment(\.dismiss) private var dismiss
    @Environment(\.voiceOverLocalization) private var voiceOver
    @StateObject private var documentLoader = EPUBDocumentLoader()
    @State private var currentPageIndex = 0
    @State private var windowSize: CGSize?
    @State private var hasFinishedInitialLoading = false

    let book: Book
    let documentService: any BookDocumentService
    let onStartExchangeReading: (() -> Void)?

    init(
        book: Book,
        documentService: any BookDocumentService,
        onStartExchangeReading: (() -> Void)? = nil
    ) {
        self.book = book
        self.documentService = documentService
        self.onStartExchangeReading = onStartExchangeReading
    }

    private var displaysTwoPages: Bool {
        guard let windowSize else { return false }
        return ReadingPageDisplayPolicy.displaysTwoPages(
            in: CGSize(width: min(windowSize.width, windowLayout.width), height: windowSize.height),
            isExpandedDuo: isDuoDevice && !isDuoFolded
        )
    }

    private var previewPageCount: Int {
        documentLoader.document?.pageSequence(for: .preview).totalPageCount ?? 0
    }

    private var isOpeningPreview: Bool {
        documentLoader.errorMessage == nil && !hasFinishedInitialLoading
    }

    var body: some View {
        previewNavigationView
        .background(Color(EPUBReadingAppearance.background).ignoresSafeArea())
        .background {
            ReadingWindowSizeObserver { windowSize = $0 }
        }
        .task {
            // 보여 줄 앞 8쪽을 채울 만큼만 본문을 측정해 바로 연다
            await documentLoader.load(
                book: book,
                service: documentService,
                pageLimit: ReadingPageSequence.previewPageLimit
            )
        }
    }
}

private extension BookPreviewView {
    var previewNavigationView: some View {
        NavigationStack {
            ZStack {
                Color(EPUBReadingAppearance.background).ignoresSafeArea()
                previewContent
                    .allowsHitTesting(!isOpeningPreview)
                    .accessibilityHidden(isOpeningPreview)

                // 준비 WebView와 첫 본문은 뒤에서 계속 로드하고, 실제 표시 완료까지 안내를 유지한다.
                if isOpeningPreview {
                    previewLoadingView
                }
            }
            .voiceOverNavigationTitle("책 미리보기", accessibilityTitle: voiceOver("reading.preview.title", "책 미리보기"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color(EPUBReadingAppearance.background), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(colorScheme, for: .navigationBar)
            .tint(Color.iconPrimary)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기", systemImage: "xmark", action: dismiss.callAsFunction)
                        .labelStyle(.iconOnly)
                        .accessibilityLabel(voiceOver("creation.close", "닫기"))
                }

                if let onStartExchangeReading {
                    BookPreviewStartReadingToolbar(
                        action: onStartExchangeReading
                    )
                }
            }
        }
    }

    var previewLoadingView: some View {
        VStack(spacing: 20) {
            DoughLoadingIndicator(size: .large)
            Text("책을 불러오는 중이에요")
                .font(Font.Pretendard.headline)
                .foregroundStyle(Color.textPrimary)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, windowLayout.horizontalPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(EPUBReadingAppearance.background).ignoresSafeArea())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voiceOver("reading.preview.loading", "책 미리보기 준비 중"))
    }

    @ViewBuilder
    var previewContent: some View {
        if let document = documentLoader.document {
            VStack(spacing: 16) {
                EPUBReaderView(
                    document: document,
                    currentPageIndex: $currentPageIndex,
                    mode: .preview,
                    displaysTwoPages: displaysTwoPages,
                    onInitialLoadingFinished: { hasFinishedInitialLoading = true }
                )
                .id("\(document.id)-\(displaysTwoPages)")

                pageIndicator
            }
            .padding(.horizontal, windowLayout.horizontalPadding)
            .padding(.bottom, 20)
        } else if let errorMessage = documentLoader.errorMessage {
            ContentUnavailableView {
                Label("책을 열지 못했어요", systemImage: "book.closed")
                    .accessibilityLabel(voiceOver("reading.document.openFailed", "책을 열지 못했어요"))
            } description: {
                Text(errorMessage)
                    .accessibilityLabel(documentLoader.errorResource.map { voiceOver($0) } ?? errorMessage)
            } actions: {
                Button("다시 시도") {
                    Task {
                        hasFinishedInitialLoading = false
                        await documentLoader.load(
                            book: book,
                            service: documentService,
                            force: true,
                            pageLimit: ReadingPageSequence.previewPageLimit
                        )
                    }
                }
                .accessibilityLabel(voiceOver("room.list.loading.retry", "다시 시도"))
            }
        } else {
            if !documentLoader.preparationControllers.isEmpty {
                EPUBPreparationViews(controllers: documentLoader.preparationControllers)
            }
        }
    }

    var pageIndicator: some View {
        Text("\(min(currentPageIndex + 1, max(previewPageCount, 1))) / \(max(previewPageCount, 1))")
            .font(Font.Pretendard.body)
            .foregroundStyle(Color.textSecondary)
            .frame(minHeight: 36)
            .accessibilityLabel(voiceOver("reading.preview.page", "미리보기 \(previewPageCount)쪽 중 \(currentPageIndex + 1)쪽"))
    }
}

private struct BookPreviewStartReadingToolbar: ToolbarContent {
    @Environment(\.voiceOverLocalization) private var voiceOver
    let action: () -> Void

    var body: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .primaryAction) {
                button
            }
            .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .primaryAction) {
                button
            }
        }
    }

    private var button: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image("book")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
                    .accessibilityHidden(true)

                Text("방 만들기")
                    .font(Font.Pretendard.headline)
                    .lineLimit(1)
            }
            .padding(.horizontal, 4)
        }
        .buttonStyle(BookPreviewToolbarCapsuleButtonStyle())
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(voiceOver("creation.title", "방 만들기"))
    }
}

/// 상단 툴바의 닫기 버튼과 같은 높이(44)의 캡슐 모양 버튼
/// - 시스템 글래스 강조 스타일(glassProminent)은 이 툴바에서 버튼이 보이지 않아, 모양을 직접 그린다
private struct BookPreviewToolbarCapsuleButtonStyle: ButtonStyle {
    @ScaledMetric(relativeTo: .headline) private var height: CGFloat = 44

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color.textOnAccent)
            .padding(.horizontal, 12)
            .frame(minHeight: height)
            .background(Color.actionPrimaryBackground, in: Capsule())
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

#Preview("교환독서 시작 버튼 · 상단 배치") {
    NavigationStack {
        Color(EPUBReadingAppearance.background).ignoresSafeArea()
            .navigationTitle("책 미리보기")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기", systemImage: "xmark", action: {})
                        .labelStyle(.iconOnly)
                }
                BookPreviewStartReadingToolbar(
                    action: {}
                )
            }
    }
}

#Preview("책 미리보기 · 샘플 EPUB") {
    BookPreviewView(
        book: .mock,
        documentService: MockBookDocumentService(),
        onStartExchangeReading: {}
    )
}
