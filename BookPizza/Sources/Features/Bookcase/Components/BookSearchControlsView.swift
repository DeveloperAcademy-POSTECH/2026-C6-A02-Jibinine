//
//  BookSearchControlsView.swift
//  BookPizza
//

import SwiftUI

/// 제목과 작가를 함께 찾는 검색창과 국문·영문 필터를 조합한 책 검색 컨트롤
struct BookSearchControlsView: View {
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.voiceOverLocalization) private var voiceOver
    private var usesCompactLayout: Bool { windowLayout.usesCompactLayout }
    @Binding var searchText: String
    @Binding var languageFilter: BookLanguageFilter
    /// 검색 닫기 동작. 있으면 검색창 포커스 중 취소 버튼을 모든 크기에서 보여 주고 검색 화면을 닫는다 (방 만들기)
    /// - 검색어 없이 포커스가 풀려도 검색 화면을 닫아, 취소 버튼이 숨은 채 검색 화면에 남지 않게 한다
    var onClose: (() -> Void)? = nil
    /// 화면에 나타나자마자 검색창에 포커스를 줄지 여부 (방 만들기 검색 진입)
    var focusesOnAppear = false
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        HStack(spacing: usesCompactLayout ? 12 : Layout.controlSpacing) {
            // 교환독서 목록처럼 필터를 검색창 앞에 둔다
            languageFilterMenu

            searchFieldView

            // 교환독서·책장 탭처럼 검색창을 눌러 활성화된 동안에만 취소 버튼을 보여 준다
            if isSearchFocused && (onClose != nil || !usesCompactLayout) {
                cancelButton
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .onAppear {
            guard focusesOnAppear else { return }
            // 화면 전환이 끝난 뒤에 포커스를 줘야 키보드가 정상적으로 올라온다
            DispatchQueue.main.async { isSearchFocused = true }
        }
        .onChange(of: isSearchFocused) { _, isFocused in
            guard !isFocused, searchText.isEmpty else { return }
            onClose?()
        }
    }

    /// 검색 아이콘과 입력창을 포함한 시스템 텍스트 필드
    private var searchFieldView: some View {
        HStack(spacing: Layout.searchContentSpacing) {
            Image("search")
                .renderingMode(.template)
                .scaledToFit()
                .foregroundStyle(.accent)
                .accessibilityHidden(true)

            // placeholder는 화면에만 (VoiceOver는 아래 라벨만 읽게)
            TextField("", text: $searchText)
                .screenOnlyPlaceholder("책 제목, 작가 검색", isShown: searchText.isEmpty)
                .font(Font.Pretendard.body)
                .foregroundStyle(Color.textPrimary)
                .textFieldStyle(.plain)
                .focused($isSearchFocused)
                .submitLabel(.search)
                .accessibilityLabel(voiceOver("books.search.field", "책 제목 또는 작가 검색"))
            if usesCompactLayout && !searchText.isEmpty {
                Button(action: cancelSearch) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.textSecondary)
                        .frame(minWidth: 32, minHeight: 44)
                        .accessibilityHidden(true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(voiceOver("books.search.clear", "검색어 지우기"))
            }
        }
        .padding(.horizontal, Layout.searchHorizontalPadding)
        .frame(maxWidth: .infinity, minHeight: Layout.controlHeight)
        .platformGlassEffect(in: Capsule())
    }

    /// 검색 취소와 전체 목록 복원용 시스템 버튼
    private var cancelButton: some View {
        Button {
            cancelSearch()
            onClose?()
        } label: {
            Image("x")
                .renderingMode(.template)
                .scaledToFit()
                .foregroundStyle(.accent)
                .accessibilityHidden(true)
        }
        .buttonStyle(.plain)
        .frame(width: Layout.controlHeight, height: Layout.controlHeight)
        .contentShape(Circle())
        .platformGlassEffect(interactive: true, in: Circle())
        .accessibilityLabel(onClose == nil
            ? voiceOver("books.search.cancel", "검색 취소")
            : voiceOver("books.search.close", "검색 닫기"))
    }

    /// 교환독서 목록의 상태 필터와 같은 형태의 국문·영문 필터
    private var languageFilterMenu: some View {
        Menu {
            Picker("언어", selection: $languageFilter) {
                ForEach(BookLanguageFilter.allCases) { filter in
                    Text(verbatim: filter.title)
                        .accessibilityLabel(Text(verbatim: filter.accessibilityTitle(using: voiceOver)))
                        .tag(filter)
                }
            }
            .accessibilityLabel(Text(verbatim: voiceOver("books.search.language", "언어")))
        } label: {
            HStack(spacing: 6) {
                Text(languageFilter.title)
                Image("chevron-down")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: Layout.chevronSize, height: Layout.chevronSize)
                    .accessibilityHidden(true)
            }
            .font(Font.Pretendard.body)
            .foregroundStyle(Color.textAccent)
            .padding(.horizontal, Layout.filterHorizontalPadding)
            .frame(minHeight: Layout.controlHeight)
            .platformGlassEffect(interactive: true, in: Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(voiceOver("books.search.languageFilter", "언어 필터"))
        .accessibilityValue(languageFilter.accessibilityTitle(using: voiceOver))
        .accessibilityHint(voiceOver("books.search.languageHint", "목록에 표시할 책의 언어를 선택해요."))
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
        static let filterHorizontalPadding: CGFloat = 12
        static let chevronSize: CGFloat = 18
    }
}

private extension BookLanguageFilter {
    func accessibilityTitle(using voiceOver: VoiceOverLocalization) -> String {
        switch self {
        case .all: voiceOver("books.search.language.all", "전체")
        case .korean: voiceOver("books.search.language.korean", "국문")
        case .english: voiceOver("books.search.language.english", "영문")
        }
    }
}

#Preview {
    @Previewable @State var searchText = ""
    @Previewable @State var languageFilter: BookLanguageFilter = .all

    BookSearchControlsView(
        searchText: $searchText,
        languageFilter: $languageFilter
    )
    .padding(32)
}
