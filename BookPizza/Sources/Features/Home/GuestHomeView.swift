import SwiftUI

/// 로그인 전에도 같은 홈 구성을 제공하고, 교환독서 동작에서 로그인을 요청한다.
struct GuestHomeView: View {
    @Environment(\.requestAuthentication) private var requestAuthentication
    @State private var homeViewModel = HomeViewModel(roomsByRecentReading: [])

    // 공개 책 조회·표지 주입 인터페이스는 추천 화면 연결 단계에서 사용한다.
    private let bookService: any BookService
    private let coverAssetNames: [Book.ID: String]

    init(bookService: any BookService, coverAssetNames: [Book.ID: String] = [:]) {
        self.bookService = bookService
        self.coverAssetNames = coverAssetNames
    }

    var body: some View {
        HomeView(
            viewModel: homeViewModel,
            currentUser: nil,
            onCreateRoom: { requestAuthentication() },
            onJoinWithCode: { requestAuthentication() }
        )
    }
}

#Preview("Guest Home") {
    NavigationStack {
        GuestHomeView(bookService: AppServices.makeMock(isSignedIn: false).book)
    }
}
