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
    let roomId: String
    let toppings: [RoomCardCharacter]
    let onComplete: () -> Void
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

                    commentInput
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: geometry.size.height)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .padding(.horizontal, 32)
        .padding(.top, 12)
        .background(Color.surfaceCanvas.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            actions
        }
        .toolbar(.hidden, for: .navigationBar, .tabBar)
    }

    private var completionMessage: some View {
        VStack(spacing: 50) {
            HStack(alignment: .bottom, spacing: 8) {
                Image("tada-pizza")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 88, height: 87.47)

                RoomPizzaView(roomId: roomId, toppings: toppings, progress: 1)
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
    }

    private var actions: some View {
        VStack(spacing: 20) {
            // TODO: 다음 커밋에서 Mock 저장·작성 자격 확인·저장 후 상세 갱신을 연결한다.
            Button("완료") {
                isContentFocused = false
                onComplete()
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
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 12)
        .background(Color.surfaceCanvas)
    }
}

private struct BookReviewPreview: View {
    @State private var viewModel = BookReviewViewModel()
    @State private var showsFeedback = false
    @State private var feedback = ""

    init() {
        RoomPreviewFonts.registerIfNeeded()
    }

    var body: some View {
        VStack(spacing: 0) {
            BookReviewView(
                viewModel: viewModel,
                roomId: Room.mockReading.id,
                toppings: RoomCardCharacter.allCases,
                onComplete: {
                    feedback = "별점 \(viewModel.rating ?? 0)점\n한줄평: \(viewModel.content.isEmpty ? "없음" : viewModel.content)\n\nPreview 입력 확인이며 아직 저장하지 않아요."
                    showsFeedback = true
                },
                onLater: {
                    feedback = "나중에 하기 선택 · 화면 닫기는 진입 화면 연결 시 적용해요."
                    showsFeedback = true
                }
            )

            Menu("Preview 상태") {
                Button("미작성") { viewModel = BookReviewViewModel() }
                Button("별점만 선택") { viewModel = BookReviewViewModel(rating: 3.5) }
                Button("별점과 한줄평") {
                    viewModel = BookReviewViewModel(rating: 3, content: "아주 재밌네요")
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
}

#Preview("책 리뷰 작성 · 세로", traits: .portrait) {
    BookReviewPreview()
}

#Preview("책 리뷰 작성 · 가로", traits: .landscapeRight) {
    BookReviewPreview()
}
