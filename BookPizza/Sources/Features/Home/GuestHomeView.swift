import SwiftUI

/// 로그인 전에도 같은 홈 구성을 제공하고, 교환독서 동작에서 로그인을 요청한다.
struct GuestHomeView: View {
    @Environment(\.requestAuthentication) private var requestAuthentication
    @State private var homeViewModel = HomeViewModel(roomsByRecentReading: [])

    // 게스트도 공개 책 상세를 열 수 있도록 앱 서비스와 표지를 전달한다.
    private let isActive: Bool
    private let services: AppServices
    private let coverAssetNames: [Book.ID: String]

    init(services: AppServices, isActive: Bool = true, coverAssetNames: [Book.ID: String] = [:]) {
        self.isActive = isActive
        self.services = services
        self.coverAssetNames = coverAssetNames
    }

    var body: some View {
        HomeView(
            viewModel: homeViewModel,
            currentUser: nil,
            isActive: isActive,
            coverAssetNameForBook: { coverAssetNames[$0] },
            onCreateRoom: { requestAuthentication() },
            onJoinWithCode: { requestAuthentication() }
        )
        .environment(\.services, services)
    }
}

#Preview("Guest Home") {
    NavigationStack {
        GuestHomeView(services: AppServices.makeMock(isSignedIn: false))
            .environment(BookDetailOverlayCoordinator())
    }
}
