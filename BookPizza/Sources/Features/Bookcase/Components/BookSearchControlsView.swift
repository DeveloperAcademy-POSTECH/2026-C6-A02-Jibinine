//
//  BookSearchControlsView.swift
//  BookPizza
//

import SwiftUI

/// 제목과 작가를 함께 찾는 책 검색 컨트롤
struct BookSearchControlsView: View {
    @Environment(\.appWindowLayout) private var windowLayout
    private var usesCompactLayout: Bool { windowLayout.usesCompactLayout }
    @Binding var searchText: String
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        HStack(spacing: usesCompactLayout ? 12 : Layout.controlSpacing) {
            searchFieldView

            if !usesCompactLayout {
                cancelButton
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// 검색 아이콘과 입력창을 포함한 시스템 텍스트 필드
    private var searchFieldView: some View {
        HStack(spacing: Layout.searchContentSpacing) {
            Image("search")
                .renderingMode(.template)
                .scaledToFit()
                .foregroundStyle(.accent)

            TextField("책 제목, 작가 검색", text: $searchText)
                .font(Font.Pretendard.body)
                .foregroundStyle(Color.textPrimary)
                .textFieldStyle(.plain)
                .focused($isSearchFocused)
                .submitLabel(.search)
                .accessibilityLabel("책 검색")
            if usesCompactLayout && !searchText.isEmpty {
                Button(action: cancelSearch) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.textSecondary)
                        .frame(minWidth: 32, minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("검색어 지우기")
            }
        }
        .padding(.horizontal, Layout.searchHorizontalPadding)
        .frame(maxWidth: .infinity, minHeight: Layout.controlHeight)
        .platformGlassEffect(in: Capsule())
    }

    /// 검색 취소와 전체 목록 복원용 시스템 버튼
    private var cancelButton: some View {
        Button(action: cancelSearch) {
            Image("x")
                .renderingMode(.template)
                .scaledToFit()
                .foregroundStyle(.accent)
        }
        .buttonStyle(.plain)
        .frame(width: Layout.controlHeight, height: Layout.controlHeight)
        .contentShape(Circle())
        .platformGlassEffect(interactive: true, in: Circle())
        .accessibilityLabel("검색 취소")
    }

    /// 검색어 초기화와 키보드 포커스 해제
    private func cancelSearch() {
        searchText = ""
        isSearchFocused = false
    }
}

private extension BookSearchControlsView {
    enum Layout {
        static let controlHeight: CGFloat = 48
        static let controlSpacing: CGFloat = 20
        static let searchContentSpacing: CGFloat = 12
        static let searchHorizontalPadding: CGFloat = 16
    }
}

#Preview {
    @Previewable @State var searchText = ""

    BookSearchControlsView(
        searchText: $searchText
    )
    .padding(32)
}
