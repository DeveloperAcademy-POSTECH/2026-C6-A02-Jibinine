import Combine
import Foundation

/// 확인 버튼을 누른 경우에만 진도 100% 저장 → 완독 처리를 순서대로 실행한다.
@MainActor
final class ReadingCompletionViewModel: ObservableObject {
    struct Completion {
        let participants: [Participant]
        let participant: Participant
        let newlyFinished: Bool
    }

    @Published private(set) var isCompleting = false
    @Published private(set) var errorMessage: String?

    func complete(book: Book, participant: Participant, totalPageCount: Int,
                  bookService: any BookService, roomService: any RoomService) async -> Completion? {
        guard !isCompleting else { return nil }
        isCompleting = true
        errorMessage = nil
        defer { isCompleting = false }

        do {
            guard !book.id.isEmpty, !participant.roomId.isEmpty, !participant.userId.isEmpty else {
                throw ServiceError.notFound
            }
            let storagePath = book.epubStoragePath ?? ""
            var measuredBook = book
            try measuredBook.recordEPUBPageCount(totalPageCount, storagePath: storagePath)

            async let roomResult = roomService.fetchRoom(id: participant.roomId)
            async let participantsResult = roomService.fetchParticipants(roomId: participant.roomId)
            let (room, members) = try await (roomResult, participantsResult)
            guard room.id == participant.roomId, room.bookId == book.id,
                  let me = members.first(where: {
                      $0.roomId == participant.roomId && $0.userId == participant.userId
                  }) else { throw ServiceError.notFound }
            try Task.checkCancellation()

            // 가로 펼침의 왼쪽 쪽수가 아니라 소감까지 포함한 마지막 쪽수를 저장한다.
            // 분모를 먼저 저장해야 다른 화면에서도 currentPage / 총쪽수가 정확히 100%가 된다.
            try await bookService.updateEPUBPageCount(
                bookId: book.id, storagePath: storagePath, pageCount: totalPageCount
            )
            try Task.checkCancellation()
            try await roomService.updateCurrentPage(
                roomId: participant.roomId, userId: participant.userId, page: totalPageCount
            )
            try Task.checkCancellation()
            if !me.isFinished {
                try await roomService.finishReading(roomId: participant.roomId, userId: participant.userId)
            }
            // 진도·완독 저장이 모두 성공한 뒤에만 리뷰 화면을 열 수 있다.
            var finishedParticipant = me
            finishedParticipant.currentPage = totalPageCount
            finishedParticipant.finishedAt = me.finishedAt ?? .now
            return Completion(participants: members, participant: finishedParticipant, newlyFinished: !me.isFinished)
        } catch is CancellationError {
            return nil
        } catch let error as Book.EPUBPaginationError {
            errorMessage = error.localizedDescription
            return nil
        } catch {
            errorMessage = "완독 처리하지 못했어요. 잠시 후 다시 시도해 주세요."
            return nil
        }
    }

    func dismissError() { errorMessage = nil }
}
