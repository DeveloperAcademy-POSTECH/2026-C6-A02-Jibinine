//
//  ReadingProgressViewModel.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/24/26.
//

import Foundation
import Observation

/// EPUB 전체 쪽수와 마지막 읽은 위치의 저장 순서·중복 요청·실패 안내를 관리한다.
@MainActor
@Observable
final class ReadingProgressViewModel {
    private(set) var isSaving = false
    private(set) var errorMessage: String?

    func save(
        book: Book,
        participant: Participant,
        page: Int,
        totalPageCount: Int,
        bookService: any BookService,
        roomService: any RoomService
    ) async -> Bool {
        guard !isSaving else { return false }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        do {
            guard !book.id.isEmpty, !participant.roomId.isEmpty, !participant.userId.isEmpty,
                  page > 0, page <= totalPageCount else {
                errorMessage = String(localized: "독서 위치와 참여 정보를 확인한 뒤 다시 시도해 주세요.")
                return false
            }
            let storagePath = book.epubStoragePath ?? ""
            var measuredBook = book
            try measuredBook.recordEPUBPageCount(totalPageCount, storagePath: storagePath)
            try Task.checkCancellation()

            // 분모가 먼저 저장돼야 다른 화면도 같은 EPUB 쪽수로 진도를 계산할 수 있다.
            // 두 번째 저장만 실패해도 같은 값으로 재시도할 수 있도록 각각 멱등적으로 저장한다.
            try await PerformanceSignpost.measureLoading("ReadingPageCountSync") {
                try await bookService.updateEPUBPageCount(
                    bookId: book.id, storagePath: storagePath, pageCount: totalPageCount
                )
            }
            try Task.checkCancellation()
            try await PerformanceSignpost.measureLoading("ReadingPositionSave") {
                try await roomService.updateCurrentPage(
                    roomId: participant.roomId, userId: participant.userId, page: page
                )
            }
            return true
        } catch is CancellationError {
            return false
        } catch let error as Book.EPUBPaginationError {
            errorMessage = error.localizedDescription
            return false
        } catch {
            errorMessage = String(localized: "읽던 위치는 이 화면에 유지돼요. 잠시 후 다시 시도해 주세요.")
            return false
        }
    }

    func dismissError() {
        errorMessage = nil
    }
}
