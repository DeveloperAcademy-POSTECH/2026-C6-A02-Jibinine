//
//  RoomDetailHeaderView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/15/26.
//

import SwiftUI

/// 방 상세 상단의 책 표지, 방·책 정보와 상태별 피자·읽기·리뷰 버튼.
struct RoomDetailHeaderView: View {
    let data: RoomDetailDisplayData
    let readingPeriodText: String
    let readButtonTitle: String
    let isRoomFinished: Bool
    let showsReviewButton: Bool
    let coverAssetName: String?
    let onReadBook: () -> Void
    let onOpenBook: () -> Void
    let onWriteReview: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            bookCover

            VStack(alignment: .leading, spacing: 28) {
                HStack(alignment: .top, spacing: 0) {
                    roomAndBookInformation
                        .frame(maxWidth: .infinity, alignment: .leading)

                    pizzaIllustration
                }
                .frame(minHeight: 130, alignment: .top)

                HStack(spacing: 16) {
                    readButton
                        .frame(maxWidth: showsReviewButton ? 140 : .infinity)

                    if showsReviewButton {
                        reviewButton
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var pizzaIllustration: some View {
        if isRoomFinished {
            ZStack(alignment: .topLeading) {
                // plate 에셋에는 손잡이까지 포함된다. Figma 원형 영역 밖의 손잡이도 보존한다.
                Image("plate")
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 144.97, height: 146.73)
                    .offset(x: -18.61)

                RoomPizzaView(roomId: data.id, toppings: data.members.compactMap(\.character), progress: 1)
                    .frame(width: 104, height: 104)
                    .offset(x: 12.8, y: 9.53)
            }
            .frame(width: 130, height: 123.07, alignment: .topLeading)
        } else {
            Image("firepot-pizza")
                .renderingMode(.original)
                .resizable()
                .scaledToFit()
                .frame(width: 183.26, height: 130)
        }
    }

    private var roomAndBookInformation: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(data.name)
                    .font(Font.Pretendard.headline)
                    .foregroundStyle(Color.textAccent)

                HStack(spacing: 6) {
                    Image("flag")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(Color.iconSecondary)
                        .frame(width: 18, height: 18)

                    Text(readingPeriodText)
                        .font(Font.Pretendard.caption)
                        .foregroundStyle(Color.textSecondary)
                }
            }

            Button(action: onOpenBook) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 4) {
                        Text(data.bookTitle)
                            .font(Font.Pretendard.title)
                            .tracking(-0.44)
                            .fixedSize(horizontal: false, vertical: true)

                        Image("chevron-right")
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 24, height: 24)
                    }

                    Text(data.bookSubtitle)
                        .font(Font.Pretendard.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Color.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var bookCover: some View {
        Group {
            if let coverAssetName {
                Image(coverAssetName)
                    .resizable()
                    .scaledToFill()
            } else {
                AsyncImage(url: data.coverImageURL) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        Rectangle()
                            .fill(Color.surfaceInput)
                            .overlay {
                                Image("book")
                                    .renderingMode(.template)
                                    .resizable()
                                    .scaledToFit()
                                    .foregroundStyle(Color.iconSecondary)
                                    .frame(width: 40, height: 40)
                            }
                    }
                }
            }
        }
        .frame(width: 127, height: 186.44)
        .clipped()
    }

    private var readButton: some View {
        Button(action: onReadBook) {
            HStack(spacing: 10) {
                Image("book")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)

                Text(readButtonTitle)
                    .font(Font.Pretendard.headline)
            }
            .foregroundStyle(Color.textOnAccent)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                showsReviewButton ? Color.actionSecondaryBackground : Color.actionPrimaryBackground,
                in: RoundedRectangle(cornerRadius: 16)
            )
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    private var reviewButton: some View {
        Button(action: onWriteReview) {
            HStack(spacing: 10) {
                Image("pen")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)

                Text("완독 리뷰 남기기")
                    .font(Font.Pretendard.headline)
            }
            .foregroundStyle(Color.textOnAccent)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Color.actionPrimaryBackground, in: RoundedRectangle(cornerRadius: 16))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}
