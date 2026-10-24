//
//  ReadingCompletionModifier.swift
//  BookPizza
//
//  Created by kosoobin on 10/20/26.
//

import SwiftUI

/// 읽기 화면에서 돌아왔을 때 마지막 쪽까지 읽었으면 완독 처리 후 완독 화면(BookReviewView)을 띄운다.
/// - roomId에 방 ID를 넣으면 확인을 시작하고, 확인이 끝나면 다시 nil로 돌려놓는다
/// - 완독 기준: 내 currentPage ≥ 책 pageCount, 아직 완독 처리(finishedAt) 전
/// - 리뷰는 완독한 사람만 쓸 수 있어서(BookReviewViewModel) 완독 처리를 화면보다 먼저 한다
/// - 전원이 완독하면 finishReading이 방 상태도 finished로 바꾼다
struct ReadingCompletionModifier: ViewModifier {
    @Binding var roomId: String?
    let userID: AppUser.ID
    let services: AppServices
    /// 완독 화면이 닫힌 뒤 호출 (상세·목록 새로고침용)
    let onFinished: () -> Void

    @State private var presentation: Presentation?

    private struct Presentation: Identifiable {
        let id = UUID()
        let viewModel: BookReviewViewModel
        let toppings: [RoomCardCharacter]
    }

    func body(content: Content) -> some View {
        content
            .task(id: roomId) { await checkCompletion() }
            .fullScreenCover(item: $presentation, onDismiss: onFinished) { presentation in
                BookReviewView(
                    viewModel: presentation.viewModel,
                    toppings: presentation.toppings,
                    onComplete: { _ in self.presentation = nil },
                    onLater: { self.presentation = nil }
                )
            }
    }

    private func checkCompletion() async {
        guard let roomId else { return }
        defer { self.roomId = nil }

        do {
            let room = try await services.room.fetchRoom(id: roomId)
            async let bookResult = services.book.fetchBook(id: room.bookId)
            async let membersResult = services.room.fetchParticipants(roomId: roomId)
            let (book, members) = try await (bookResult, membersResult)
            let pageCount = book.progressPageCount

            guard let me = members.first(where: { $0.userId == userID }),
                  me.finishedAt == nil,
                  pageCount > 0,
                  me.currentPage >= pageCount else { return }

            try await services.room.finishReading(roomId: roomId, userId: userID)
            AnalyticsTracker.send(.bookFinished)
            presentation = Presentation(
                viewModel: BookReviewViewModel(
                    roomId: roomId,
                    bookId: room.bookId,
                    userId: userID,
                    roomService: services.room,
                    reviewService: services.review
                ),
                toppings: members.compactMap { RoomCardCharacter(participantColor: $0.color) }
            )
        } catch {
            // 실패해도 다음에 마지막 쪽에서 나올 때 다시 확인된다
            #if DEBUG
            print("[ReadingCompletion] 방 \(roomId) 완독 확인 실패: \(error)")
            #endif
        }
    }
}

extension View {
    /// 읽기 화면에서 돌아온 방의 완독 여부를 확인하고, 완독이면 완독 화면을 띄운다
    func readingCompletion(
        roomId: Binding<String?>,
        userID: AppUser.ID,
        services: AppServices,
        onFinished: @escaping () -> Void
    ) -> some View {
        modifier(ReadingCompletionModifier(roomId: roomId, userID: userID, services: services, onFinished: onFinished))
    }
}
