//
//  BookReviewView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/20/26.
//

import SwiftUI

/// 개인 완독 후 별점과 선택 한줄평을 작성하는 화면.
struct BookReviewView: View {
    @Bindable var viewModel: BookReviewViewModel
    let toppings: [RoomCardCharacter]
    let onComplete: (Review) -> Void
    let onLater: () -> Void

    @FocusState private var isContentFocused: Bool

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 32) {
                    completionMessage

                    BookReviewRatingPicker(
                        rating: viewModel.rating,
                        onSelectRating: viewModel.selectRating
                    )
                    .disabled(viewModel.isSubmitting || viewModel.completedReview != nil)

                    commentInput
                        .disabled(viewModel.isSubmitting || viewModel.completedReview != nil)
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: geometry.size.height)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .analyticsScreen(.bookReview)
        .deferRoomJoinPushNavigation()
        .padding(.horizontal, 32)
        .padding(.top, 12)
        .background(Color.surfaceCanvas.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            actions
        }
        .toolbar(.hidden, for: .navigationBar, .tabBar)
        .interactiveDismissDisabled(viewModel.isSubmitting)
        .alert(
            viewModel.feedback?.title ?? "",
            isPresented: Binding(
                get: { viewModel.feedback != nil },
                set: { if !$0 { viewModel.dismissFeedback() } }
            ),
            presenting: viewModel.feedback
        ) { feedback in
            Button("확인") {
                if case let .alreadyReviewed(review) = feedback { onComplete(review) }
                viewModel.dismissFeedback()
            }
        } message: { feedback in
            Text(feedback.message)
        }
    }

    private var completionMessage: some View {
        VStack(spacing: 50) {
            HStack(alignment: .bottom, spacing: 8) {
                Image("tada-pizza")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 88, height: 87.47)

                RoomPizzaView(roomId: viewModel.roomId, toppings: toppings, progress: 1)
                    .frame(width: 85.71, height: 85.71)
                    .padding(.horizontal, 7.145)
                    .padding(.top, 7.215)
                    .padding(.bottom, 7.215)
                    .background(alignment: .topTrailing) {
                        // plate 에셋은 손잡이까지 포함한다. 피자는 원형 판 안에 맞추고 손잡이는 아래로 드러낸다.
                        Image("plate")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 121.16, height: 122.68)
                    }
            }

            VStack(spacing: 8) {
                Text("완독을 축하합니다!")
                    .font(Font.Pretendard.display)
                    .tracking(-0.56)
                    .foregroundStyle(Color.textPrimary)

                Text("책에 대한 별점과 한줄평을 남겨 주세요.")
                    .font(Font.Pretendard.body)
                    .foregroundStyle(Color.textSecondary)
                    .frame(height: 20)
            }
            .multilineTextAlignment(.center)
        }
    }

    private var commentInput: some View {
        TextField(
            "",
            text: $viewModel.content,
            prompt: Text("책 한줄평 입력하기").foregroundStyle(Color.textTertiary)
        )
        .font(Font.Pretendard.body)
        .foregroundStyle(Color.textPrimary)
        .focused($isContentFocused)
        .submitLabel(.done)
        .onSubmit { isContentFocused = false }
        .frame(height: 40, alignment: .topLeading)
        .padding(20)
        .background(Color.surfaceInput, in: RoundedRectangle(cornerRadius: 16))
        .analyticsMask()
    }

    private var actions: some View {
        VStack(spacing: 20) {
            Button {
                isContentFocused = false
                Task {
                    if let review = await viewModel.submit() { onComplete(review) }
                }
            } label: {
                if viewModel.isSubmitting {
                    HStack(spacing: 8) {
                        ProgressView().tint(Color.textOnAccent)
                        Text("저장 중...")
                    }
                } else {
                    Text("완료")
                }
            }
            .buttonStyle(.primary)
            .disabled(!viewModel.canComplete)

            Button("나중에 할게요") {
                isContentFocused = false
                onLater()
            }
            .font(Font.Pretendard.body)
            .foregroundStyle(Color.textTertiary)
            .frame(height: 20)
            .buttonStyle(.plain)
            .disabled(viewModel.isSubmitting)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 12)
        .background(Color.surfaceCanvas)
    }
}

private struct BookReviewPreview: View {
    @State private var viewModel: BookReviewViewModel
    @State private var showsFeedback = false
    @State private var feedback = ""

    init() {
        RoomPreviewFonts.registerIfNeeded()
        _viewModel = State(initialValue: Self.makeViewModel())
    }

    var body: some View {
        VStack(spacing: 0) {
            BookReviewView(
                viewModel: viewModel,
                toppings: RoomCardCharacter.allCases,
                onComplete: { review in
                    feedback = "Mock 저장 완료\n별점 \(review.rating)점\n한줄평: \(review.content.isEmpty ? "없음" : review.content)"
                    showsFeedback = true
                },
                onLater: {
                    viewModel = Self.makeViewModel()
                    feedback = "입력 내용을 폐기했어요."
                    showsFeedback = true
                }
            )

            Menu("Preview 상태") {
                Button("미작성") { viewModel = Self.makeViewModel() }
                Button("별점만 선택") { viewModel = Self.makeViewModel(rating: 3.5) }
                Button("별점과 한줄평") {
                    viewModel = Self.makeViewModel(rating: 3, content: "아주 재밌네요")
                }
            }
            .font(Font.Pretendard.caption)
            .padding(8)
        }
        .preferredColorScheme(.light)
        .alert("Preview", isPresented: $showsFeedback) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(feedback)
        }
    }

    private static func makeViewModel(rating: Double? = nil, content: String = "") -> BookReviewViewModel {
        let room = Room.mockReading
        let participants = Participant.mocksInRoom(room.id).map { original in
            var participant = original
            if participant.userId == AppUser.mock.id { participant.finishedAt = .now }
            return participant
        }
        return BookReviewViewModel(
            roomId: room.id, bookId: room.bookId, userId: AppUser.mock.id,
            roomService: MockRoomService(rooms: [room], participants: participants),
            reviewService: MockReviewService(reviews: []), rating: rating, content: content
        )
    }
}

#Preview("책 리뷰 작성 · 세로", traits: .portrait) {
    BookReviewPreview()
}

#Preview("책 리뷰 작성 · 가로", traits: .landscapeRight) {
    BookReviewPreview()
}
