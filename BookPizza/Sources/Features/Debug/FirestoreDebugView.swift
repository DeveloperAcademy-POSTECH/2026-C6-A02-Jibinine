//
//  FirestoreDebugView.swift
//  BookPizza
//
//  Created by kosoobin on 10/6/26.
//

#if DEBUG
import SwiftUI

/// 개발용: Firestore Service 동작 확인 화면 (DEBUG 빌드에만 포함, 임시 화면이라 MVVM 미적용)
/// ⚠️ 실행하면 Firestore 전체가 목업 데이터로 초기화된다
struct FirestoreDebugView: View {
    @Environment(\.services) private var services
    @State private var logs: [String] = []
    @State private var isRunning = false

    var body: some View {
        NavigationStack {
            List(logs.indices, id: \.self) { index in
                Text(logs[index])
                    .font(.system(.callout, design: .monospaced))
            }
            .overlay {
                if logs.isEmpty {
                    ContentUnavailableView(
                        "Firestore 테스트",
                        systemImage: "flame",
                        description: Text("DB를 목업 데이터로 초기화한 뒤 Service 기능을 차례로 확인합니다.")
                    )
                }
            }
            .navigationTitle("Firestore 테스트")
            .toolbar {
                Button(isRunning ? "실행 중..." : "DB 초기화 + 테스트") {
                    Task { await runAllTests() }
                }
                .disabled(isRunning)
            }
        }
    }

    // MARK: - Test

    private func runAllTests() async {
        logs = []
        isRunning = true
        defer { isRunning = false }

        do {
            log("── 1. 목업 데이터 업로드")
            try await FirestoreSeeder.resetWithMocks()
            log("✅ 업로드 완료")

            log("── 2. Book")
            let books = try await services.book.fetchBooks()
            check("전체 조회 (\(books.count)권)", books.count == Book.mocks.count)
            let searched = try await services.book.searchBooks(keyword: "모순", by: .title)
            check("제목 검색 '모순'", searched.map(\.id) == ["book-2"])
            let wishlistBooks = try await services.book.fetchBooks(ids: AppUser.mock.wishlistBookIds)
            check("여러 권 id로 조회", wishlistBooks.count == AppUser.mock.wishlistBookIds.count)

            log("── 3. User")
            try await services.user.addToWishlist(userId: "user-1", bookId: "book-2")
            try await services.user.addToWishlist(userId: "user-1", bookId: "book-2")
            var me = try await services.user.fetchUser(id: "user-1")
            check("위시리스트 추가 (중복 없이)", me.wishlistBookIds.filter { $0 == "book-2" }.count == 1)
            try await services.user.removeFromWishlist(userId: "user-1", bookId: "book-2")
            me = try await services.user.fetchUser(id: "user-1")
            check("위시리스트 제거", !me.wishlistBookIds.contains("book-2"))
            try await services.user.updateNickname(userId: "user-1", nickname: "이브이2")
            me = try await services.user.fetchUser(id: "user-1")
            check("닉네임 수정", me.nickname == "이브이2")

            log("── 4. Room")
            let myRooms = try await services.room.fetchRooms(userId: "user-1")
            check("내 방 목록 (\(myRooms.count)개)", myRooms.count == 3)
            var room = try await services.room.createRoom(name: "테스트방", bookId: "book-4", hostId: "user-2", hostColor: .color1)
            let roomId = room.id
            check("방 생성 → waiting", room.status == .waiting)
            let found = try await services.room.fetchRoom(code: room.code)
            check("초대 코드로 찾기 (\(room.code))", found.id == roomId)
            _ = try await services.room.joinRoom(roomId: roomId, userId: "user-3", color: .color2)
            room = try await services.room.fetchRoom(id: roomId)
            check("2명 입장 → reading", room.status == .reading)
            await expectError("같은 색으로 입장 → colorAlreadyTaken", .colorAlreadyTaken) {
                _ = try await services.room.joinRoom(roomId: roomId, userId: "user-4", color: .color2)
            }
            await expectError("이미 참여한 방 입장 → alreadyJoined", .alreadyJoined) {
                _ = try await services.room.joinRoom(roomId: roomId, userId: "user-3", color: .color3)
            }
            try await services.room.updateCurrentPage(roomId: roomId, userId: "user-3", page: 120)
            let members = try await services.room.fetchParticipants(roomId: roomId)
            check("참여자 \(members.count)명, 페이지 저장", members.count == 2 && members.first { $0.userId == "user-3" }?.currentPage == 120)

            log("── 5. 완독")
            try await services.room.finishReading(roomId: roomId, userId: "user-2")
            room = try await services.room.fetchRoom(id: roomId)
            check("1명 완독 → 아직 reading", room.status == .reading)
            try await services.room.finishReading(roomId: roomId, userId: "user-3")
            room = try await services.room.fetchRoom(id: roomId)
            check("전원 완독 → finished + endDate", room.status == .finished && room.endDate != nil)

            log("── 6. Review")
            let review = Review(
                id: UUID().uuidString,
                userId: "user-2",
                bookId: "book-4",
                roomId: roomId,
                rating: 4.5,
                content: "테스트 리뷰",
                createdAt: .now
            )
            try await services.review.createReview(review)
            let reviews = try await services.review.fetchReviews(bookId: "book-4")
            check("리뷰 작성 후 조회", reviews.contains { $0.id == review.id })

            log("── 테스트 끝")
        } catch {
            log("❌ 에러: \(error)")
        }
    }

    // MARK: - Helpers

    private func log(_ message: String) {
        logs.append(message)
    }

    private func check(_ title: String, _ passed: Bool) {
        log((passed ? "✅ " : "❌ ") + title)
    }

    /// 특정 ServiceError가 나야 성공
    private func expectError(_ title: String, _ expected: ServiceError, _ action: () async throws -> Void) async {
        do {
            try await action()
            check(title + " (에러가 안 남)", false)
        } catch let error as ServiceError {
            check(title, error == expected)
        } catch {
            check(title + " (\(error))", false)
        }
    }
}
#endif
