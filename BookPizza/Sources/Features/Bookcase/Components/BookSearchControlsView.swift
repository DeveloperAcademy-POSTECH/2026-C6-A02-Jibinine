//
//  BookSearchControlsView.swift
//  BookPizza
//

import SwiftUI

/// 검색어 입력과 검색 기준 선택을 조합한 책 검색 컨트롤
struct BookSearchControlsView: View {
    @Environment(\.appWindowLayout) private var windowLayout
    private var usesCompactLayout: Bool { windowLayout.usesCompactLayout }
    @Binding var searchText: String
    @Binding var searchField: BookSearchField
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        HStack(spacing: usesCompactLayout ? 12 : Layout.controlSpacing) {
            searchFieldView

            if usesCompactLayout {
                Menu {
                    Picker("검색 기준", selection: $searchField) {
                        Text("제목").tag(BookSearchField.title)
                        Text("작가").tag(BookSearchField.author)
                    }
                } label: {
                    HStack(spacing: 8) {
                        Text(searchField == .title ? "제목" : "작가")
                        Image(systemName: "chevron.down").font(.caption)
                    }
                    .font(Font.Pretendard.body)
                    .foregroundStyle(Color.textAccent)
                    .padding(.horizontal, 12)
                    .frame(height: Layout.controlHeight)
                    .platformGlassEffect(interactive: true, in: Capsule())
                }
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityLabel("검색 기준")
            } else {
                cancelButton
                searchScopeControl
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

            TextField(searchPrompt, text: $searchText)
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

    /// 제목과 작가 중 하나를 선택하는 Liquid Glass 검색 기준 컨트롤
    private var searchScopeControl: some View {
        HStack(spacing: Layout.scopeSpacing) {
            searchScopeButton("제목", field: .title)

            searchScopeButton("작가", field: .author)
        }
        .padding(.horizontal, Layout.scopeHorizontalPadding)
        .frame(height: Layout.controlHeight)
        .platformGlassEffect(interactive: true, in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("검색 기준")
    }

    /// 검색 기준 변경과 선택 상태 표시용 시스템 버튼
    private func searchScopeButton(
        _ title: String,
        field: BookSearchField
    ) -> some View {
        let isSelected = searchField == field

        return Button {
            searchField = field
        } label: {
            Text(title)
                .font(Font.Pretendard.body)
                .foregroundStyle(
                    isSelected
                        ? Color.textAccent
                        : Color.selectionTabTextDefault
                )
                .frame(
                    width: Layout.scopeButtonWidth,
                    height: Layout.scopeButtonHeight
                )
                .background {
                    if isSelected {
                        Capsule()
                            .fill(Color.selectionTabBackgroundSelected)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// 현재 검색 기준 기반 안내 문구
    private var searchPrompt: String {
        switch searchField {
        case .title:
            "책 제목 검색"
        case .author:
            "작가 검색"
        }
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
        static let scopeSpacing: CGFloat = 8
        static let scopeHorizontalPadding: CGFloat = 4
        static let scopeButtonWidth: CGFloat = 50
        static let scopeButtonHeight: CGFloat = 34
    }
}

#Preview {
    @Previewable @State var searchText = ""
    @Previewable @State var searchField: BookSearchField = .title

    BookSearchControlsView(
        searchText: $searchText,
        searchField: $searchField
    )
    .padding(32)
}
