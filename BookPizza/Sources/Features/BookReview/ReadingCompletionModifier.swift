//
//  ReadingCompletionModifier.swift
//  BookPizza
//
//  Created by kosoobin on 10/20/26.
//

import SwiftUI

/// '완독하기' 요청에 진도·완독을 저장한다. 이미 평가한 책이면 리뷰 화면을 건너뛴다.
struct ReadingCompletionModifier: ViewModifier {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Binding var isRequested: Bool
    let book: Book
    @Binding var participant: Participant
    let totalPageCount: Int
    let services: AppServices
    /// 리뷰 완료·나중에 할게요·기존 리뷰 확인 후 독서를 마치고 방 상세로 돌아간다.
    let onFinished: () -> Void

    @StateObject private var completion = ReadingCompletionViewModel()
    @State private var presentation: Presentation?
    @State private var showsExistingReviewAlert = false

    private struct Presentation: Identifiable {
        let id = UUID()
        let viewModel: BookReviewViewModel
        let toppings: [RoomCardCharacter]
    }

    func body(content: Content) -> some View {
        content
            .disabled(completion.isCompleting)
            .overlay {
                if completion.isCompleting {
                    Color.clear
                        .frame(width: 112, height: 112)
                        .allowsHitTesting(false)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(voiceOver("reading.progress.saving", "독서 진도 저장 중"))
                }
            }
            .task(id: isRequested) {
                guard isRequested else { return }
                await completeReading()
                isRequested = false
            }
            .alert("완독 처리하지 못했어요", isPresented: Binding(
                get: { completion.errorMessage != nil },
                set: { if !$0 { completion.dismissError() } }
            )) {
                Button("다시 시도") {
                    completion.dismissError()
                    isRequested = true
                }
                Button("취소", role: .cancel) { completion.dismissError() }
            } message: {
                Text(completion.errorMessage ?? "")
            }
            .alert(voiceOver("reading.completion.reviewSkipped.title", "완독했어요"),
                   isPresented: $showsExistingReviewAlert) {
                Button(voiceOver("alert.ok", "확인"), action: onFinished)
            } message: {
                Text(voiceOver("reading.completion.reviewSkipped.message", "이미 리뷰를 남긴 책이라 리뷰 작성을 건너뛰어요.\n확인을 누르면 방 상세로 이동해요."))
            }
            .fullScreenCover(item: $presentation, onDismiss: onFinished) { presentation in
                BookReviewView(
                    viewModel: presentation.viewModel,
                    toppings: presentation.toppings,
                    onComplete: { _ in self.presentation = nil },
                    onLater: { self.presentation = nil }
                )
            }
    }

    private func completeReading() async {
        guard let result = await completion.complete(
            book: book, participant: participant, totalPageCount: totalPageCount,
            bookService: services.book, roomService: services.room, reviewService: services.review
        ) else { return }
        guard !Task.isCancelled else { return }
        // 완독 상태를 읽기 화면에도 돌려줘 다음으로 버튼을 숨긴다. 다른 참여자의 상태는 바꾸지 않는다.
        participant = result.participant
        if result.hasReviewedBook {
            showsExistingReviewAlert = true
            return
        }
        guard result.newlyFinished else { return }
        presentation = Presentation(
            viewModel: BookReviewViewModel(
                roomId: participant.roomId, bookId: book.id, userId: participant.userId,
                roomService: services.room, reviewService: services.review,
                userService: services.user
            ),
            toppings: result.participants.compactMap { RoomCardCharacter(participantColor: $0.color) }
        )
    }
}

extension View {
    /// 마지막 쪽 도달이나 뒤로가기가 아니라 사용자가 명시적으로 완독을 확인했을 때만 호출한다.
    func readingCompletion(
        isRequested: Binding<Bool>,
        book: Book,
        participant: Binding<Participant>,
        totalPageCount: Int,
        services: AppServices,
        onFinished: @escaping () -> Void
    ) -> some View {
        modifier(ReadingCompletionModifier(isRequested: isRequested, book: book, participant: participant,
                                            totalPageCount: totalPageCount, services: services, onFinished: onFinished))
    }
}
