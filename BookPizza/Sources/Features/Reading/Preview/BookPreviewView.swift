//
//  BookPreviewView.swift
//  BookPizza
//

import SwiftUI

/// 실제 독서 기록과 분리해 EPUB 본문을 렌더링 기준 최대 5쪽까지 보여 준다.
struct BookPreviewView: View {
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.isDuoDevice) private var isDuoDevice
    @Environment(\.isDuoFolded) private var isDuoFolded
    @Environment(\.dismiss) private var dismiss
    @StateObject private var documentLoader = EPUBDocumentLoader()
    @State private var currentPageIndex = 0
    @State private var windowSize: CGSize?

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

    var body: some View {
        Group {
            if documentLoader.document == nil && documentLoader.errorMessage == nil {
                previewLoadingView
            } else {
                previewNavigationView
            }
        }
        .background {
            ReadingWindowSizeObserver { windowSize = $0 }
        }
        .task {
            await documentLoader.load(book: book, service: documentService)
        }
    }
}

private extension BookPreviewView {
    var previewNavigationView: some View {
        NavigationStack {
            ZStack {
                Color.white.ignoresSafeArea()
                previewContent
            }
            .navigationTitle("책 미리보기")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기", systemImage: "xmark", action: dismiss.callAsFunction)
                        .labelStyle(.iconOnly)
                }

                if let onStartExchangeReading {
                    ToolbarItem(placement: .primaryAction) {
                        Button(action: onStartExchangeReading) {
                            Text(windowLayout.isCompact && !AppLayout.isPhone ? "교환독서 시작" : "이 책으로 교환독서 시작하기")
                                .font(Font.Pretendard.headline)
                                .foregroundStyle(Color.textOnAccent)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 20)
                                .frame(height: 52)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.actionPrimaryBackground)
                    }
                }
            }
        }
    }

    var previewLoadingView: some View {
        ZStack {
            if let controller = documentLoader.preparationController {
                EPUBPreparationView(controller: controller)
                    .id(ObjectIdentifier(controller))
            }

            Color.white.ignoresSafeArea()
            ProgressView()
        }
    }

    @ViewBuilder
    var previewContent: some View {
        if let document = documentLoader.document {
            VStack(spacing: 16) {
                EPUBReaderView(
                    document: document,
                    currentPageIndex: $currentPageIndex,
                    mode: .preview,
                    displaysTwoPages: displaysTwoPages
                )
                .id("\(document.id)-\(displaysTwoPages)")

                pageIndicator
            }
            .padding(.horizontal, windowLayout.horizontalPadding)
            .padding(.bottom, 20)
        } else if let errorMessage = documentLoader.errorMessage {
            ContentUnavailableView {
                Label("책을 열지 못했어요", systemImage: "book.closed")
            } description: {
                Text(errorMessage)
            } actions: {
                Button("다시 시도") {
                    Task {
                        await documentLoader.load(
                            book: book,
                            service: documentService,
                            force: true
                        )
                    }
                }
            }
        } else {
            previewLoadingView
        }
    }

    var pageIndicator: some View {
        Text("\(min(currentPageIndex + 1, max(previewPageCount, 1))) / \(max(previewPageCount, 1))")
            .font(Font.Pretendard.body)
            .foregroundStyle(Color.textSecondary)
            .frame(minHeight: 36)
            .accessibilityLabel("미리보기 \(previewPageCount)쪽 중 \(currentPageIndex + 1)쪽")
    }
}
