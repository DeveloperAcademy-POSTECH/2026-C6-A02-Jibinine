//
//  BookcaseView.swift
//  BookPizza
//
//  Created by kosoobin on 10/6/26.
//

import SwiftUI

/// 책장 탭
struct BookcaseView: View {
    @State private var viewModel: BookcaseViewModel
    /// 책장 화면의 단일 카드 선택 상태
    @State private var selectedBookID: Book.ID?

    /// 인증 연결 전 화면 개발용 Mock ViewModel 구성
    init() {
        let services = AppServices.mock
        _viewModel = State(
            initialValue: BookcaseViewModel(
                userID: AppUser.mock.id,
                bookService: services.book,
                userService: services.user
            )
        )
        _selectedBookID = State(initialValue: nil)
    }

    /// 인증 연결 이후 실제 사용자 ViewModel 주입 경계
    init(viewModel: BookcaseViewModel) {
        _viewModel = State(initialValue: viewModel)
        _selectedBookID = State(initialValue: nil)
    }

    var body: some View {
        ScrollView{
            VStack(alignment: .leading, spacing : 32) {
                Text("책장")
                    .font(Font.Pretendard.display)

                LazyVGrid(
                    columns: Layout.columns,
                    alignment: .leading,
                    spacing: Layout.verticalSpacing
                ) {
                    ForEach(viewModel.books) { book in
                        BookCardView(
                            book: book,
                            isSelected: selectedBookID == book.id,
                            isWishlisted: viewModel.isWishlisted(book),
                            isWishlistUpdating: viewModel.isUpdatingWishlist(book),
                            onSelect: {
                                selectedBookID = selectedBookID == book.id
                                    ? nil
                                    : book.id
                            },
                            onToggleWishlist: {
                                Task {
                                    await viewModel.toggleWishlist(for: book)
                                }
                            }
                        )
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 32)
            .padding(.top, 32)

        }
        .task {
            await viewModel.loadIfNeeded()
        }
    }
}

private extension BookcaseView {
    enum Layout {
        static let columns = [
            GridItem(
                .adaptive(minimum: minimumColumnWidth),
                spacing: horizontalSpacing,
                alignment: .top
            )
        ]

        static let minimumColumnWidth: CGFloat = 115
        static let horizontalSpacing: CGFloat = 13.5
        static let verticalSpacing: CGFloat = 28
    }
}

#Preview {
    BookcaseView()
}
