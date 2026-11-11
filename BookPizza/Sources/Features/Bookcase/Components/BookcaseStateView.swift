//
//  BookcaseStateView.swift
//  BookPizza
//

import SwiftUI

/// 책장 데이터 상태별 시스템 피드백 컴포넌트
struct BookcaseStateView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    enum State: Equatable {
        case loading
        case searching
        case loadFailed
        case searchFailed
        case searchEmpty
        /// 언어 필터 결과 없음 (필터별 안내 문구)
        case filterEmpty(BookLanguageFilter)

        var isEmptyResult: Bool {
            switch self {
            case .searchEmpty, .filterEmpty: true
            default: false
            }
        }
    }

    let state: State
    let onRetry: () -> Void

    init(
        state: State,
        onRetry: @escaping () -> Void = {}
    ) {
        self.state = state
        self.onRetry = onRetry
    }

    var body: some View {
        Group {
            switch state {
            case .loading:
                progressView(accessibilityLabel: voiceOver("books.library.loading", "책장 불러오는 중"))

            case .searching:
                progressView(accessibilityLabel: voiceOver("books.library.searching", "책 검색 중"))

            case .loadFailed:
                unavailableView(
                    title: "책장을 불러오지 못했어요",
                    systemImage: "exclamationmark.triangle",
                    description: "네트워크 연결을 확인한 후 다시 시도해 주세요.",
                    spokenTitle: voiceOver("books.library.loadFailed", "책장을 불러오지 못했어요"),
                    spokenDescription: voiceOver("books.library.checkConnection", "네트워크 연결을 확인한 후 다시 시도해 주세요.")
                )

            case .searchFailed:
                unavailableView(
                    title: "검색하지 못했어요",
                    systemImage: "magnifyingglass",
                    description: "잠시 후 다시 검색해 주세요.",
                    spokenTitle: voiceOver("books.library.searchFailed", "검색하지 못했어요"),
                    spokenDescription: voiceOver("books.library.retrySearch", "잠시 후 다시 검색해 주세요.")
                )

            case .searchEmpty:
                emptyResultView(message: "검색 결과가 없어요.", spokenMessage: voiceOver("creation.books.noResults", "검색 결과가 없어요."))

            case .filterEmpty(let filter):
                emptyResultView(message: filter.emptyTitle, spokenMessage: filterEmptyLabel(for: filter))
            }
        }
        .frame(maxWidth: .infinity, minHeight: state.isEmptyResult ? nil : Layout.minimumHeight)
    }

    private func filterEmptyLabel(for filter: BookLanguageFilter) -> String {
        switch filter {
        case .all: voiceOver("creation.books.empty", "등록된 책이 없어요.")
        case .korean: voiceOver("books.library.empty.korean", "국문 책이 없어요.")
        case .english: voiceOver("books.library.empty.english", "영문 책이 없어요.")
        }
    }

    /// 검색·필터 결과가 없을 때의 일러스트와 안내 문구
    private func emptyResultView(message: String, spokenMessage: String) -> some View {
        VStack(spacing: 12) {
            Image(decorative: "firepot")
                .resizable()
                .scaledToFit()
                .frame(width: 100, height: 87.709)

            Text(message)
                .font(Font.Pretendard.body)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 20)
                .accessibilityLabel(spokenMessage)
        }
        .multilineTextAlignment(.center)
    }

    /// 완료 시점을 알 수 없는 데이터 작업 표시
    private func progressView(accessibilityLabel: String) -> some View {
        ProgressView()
            .controlSize(.large)
            .accessibilityLabel(accessibilityLabel)
    }

    /// 실패 원인 안내와 재시도 동작 제공
    private func unavailableView(
        title: String,
        systemImage: String,
        description: String,
        spokenTitle: String,
        spokenDescription: String
    ) -> some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
                .accessibilityLabel(spokenTitle)
        } description: {
            Text(description)
                .accessibilityLabel(spokenDescription)
        } actions: {
            Button("다시 시도", action: onRetry)
                .buttonStyle(.borderedProminent)
                .accessibilityLabel(voiceOver("room.list.loading.retry", "다시 시도"))
        }
    }
}

private extension BookcaseStateView {
    enum Layout {
        static let minimumHeight: CGFloat = 278
    }
}

#Preview("검색 결과 없음") {
    BookcaseStateView(state: .searchEmpty)
}

#Preview("필터 결과 없음") {
    BookcaseStateView(state: .filterEmpty(.english))
}
