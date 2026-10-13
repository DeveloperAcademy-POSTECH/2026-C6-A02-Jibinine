//
//  BookcaseStateView.swift
//  BookPizza
//

import SwiftUI

/// 책장 데이터 상태별 시스템 피드백 컴포넌트
struct BookcaseStateView: View {
    enum State: Equatable {
        case loading
        case searching
        case loadFailed
        case searchFailed
        case searchEmpty(query: String)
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
                progressView(accessibilityLabel: "책장 불러오는 중")

            case .searching:
                progressView(accessibilityLabel: "책 검색 중")

            case .loadFailed:
                unavailableView(
                    title: "책장을 불러오지 못했어요",
                    systemImage: "exclamationmark.triangle",
                    description: "네트워크 연결을 확인한 후 다시 시도해 주세요."
                )

            case .searchFailed:
                unavailableView(
                    title: "검색하지 못했어요",
                    systemImage: "magnifyingglass",
                    description: "잠시 후 다시 검색해 주세요."
                )

            case let .searchEmpty(query):
                ContentUnavailableView.search(text: query)
            }
        }
        .frame(maxWidth: .infinity, minHeight: Layout.minimumHeight)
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
        description: String
    ) -> some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            Text(description)
        } actions: {
            Button("다시 시도", action: onRetry)
                .buttonStyle(.borderedProminent)
        }
    }
}

private extension BookcaseStateView {
    enum Layout {
        static let minimumHeight: CGFloat = 278
    }
}

#Preview("검색 결과 없음") {
    BookcaseStateView(
        state: .searchEmpty(query: "검색어")
    )
}
