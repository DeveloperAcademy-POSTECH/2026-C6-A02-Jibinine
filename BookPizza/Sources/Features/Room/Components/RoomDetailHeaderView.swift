//
//  RoomDetailHeaderView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/15/26.
//

import SwiftUI

/// 방 상세 상단의 책 표지, 방·책 정보와 상태별 피자·읽기·리뷰 버튼.
struct RoomDetailHeaderView: View {
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.isDuoDevice) private var isDuoDevice
    private var usesCompactLayout: Bool { windowLayout.usesCompactLayout }
    let data: RoomDetailDisplayData
    let readingIllustrationStage: RoomReadingIllustrationStage?
    let availableWidth: CGFloat
    let readingPeriodText: String
    let readButtonTitle: String
    let isRoomFinished: Bool
    let showsReviewButton: Bool
    let coverAssetName: String?
    let onReadBook: () -> Void
    let onOpenBook: () -> Void
    let onWriteReview: () -> Void

    // 표지·책 정보·화덕을 같은 줄에 둘 수 있는 공간이 있을 때만 기존 가로 배치를 사용한다.
    private var showsWideContent: Bool { availableWidth >= 600 }
    private var buttonsWidth: CGFloat { availableWidth - (showsWideContent ? 147 : 0) }
    private var showsInlineButtons: Bool { buttonsWidth >= 340 }
    private var showsSpinningDough: Bool {
        !isRoomFinished && readingIllustrationStage == .spinningDough
    }
    private let illustrationWidth: CGFloat = 183.26
    private let illustrationHeight: CGFloat = 130
    private let illustrationContentScale: CGFloat = 1.2
    private let handButtonOverlap: CGFloat = 4

    var body: some View {
        Group {
            if usesCompactLayout {
                phoneContent
            } else if showsWideContent {
                wideContent
            } else {
                compactContent
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var phoneContent: some View {
        VStack(spacing: 20) {
            HStack(alignment: .top, spacing: 12) {
                bookCover
                VStack(alignment: .leading, spacing: 12) {
                    Text(data.name)
                        .font(Font.Pretendard.caption)
                        .foregroundStyle(Color.textAccent)
                        .lineLimit(2)
                    Button(action: onOpenBook) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .center, spacing: 4) {
                                Text(data.bookTitle)
                                    .font(Font.Pretendard.headline)
                                    .lineLimit(2)
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .fixedSize()
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Text(data.bookSubtitle)
                                .font(Font.Pretendard.caption2)
                                .lineLimit(2)
                        }
                        .foregroundStyle(Color.textPrimary)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 108)
            }
            .overlay(alignment: .bottomTrailing) {
                // 본문 높이를 유지하면서 읽기 버튼 오른쪽 위에 배치한다.
                Group {
                    if showsSpinningDough { DoughSpinView() }
                    else { pizzaIllustration }
                }
                .frame(width: illustrationWidth, height: illustrationHeight)
                .scaleEffect(96 / illustrationWidth)
                .frame(width: 96, height: illustrationHeight * 96 / illustrationWidth)
                .offset(y: isDuoDevice ? -12 : 20)
                .allowsHitTesting(isRoomFinished)
                .accessibilityHidden(!isRoomFinished)
            }
            actionButtons
        }
    }

    private var wideContent: some View {
        HStack(alignment: .top, spacing: 20) {
            bookCover

            VStack(alignment: .leading, spacing: 28) {
                HStack(alignment: .top, spacing: 0) {
                    roomAndBookInformation
                        .frame(maxWidth: .infinity, alignment: .leading)

                    pizzaIllustration
                }
                .frame(minHeight: 130, alignment: .top)

                actionButtons
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var compactContent: some View {
        VStack(alignment: .leading, spacing: 28) {
            let bookLayout = availableWidth >= 350
                ? AnyLayout(HStackLayout(alignment: .top, spacing: 20))
                : AnyLayout(VStackLayout(alignment: .leading, spacing: 20))

            bookLayout {
                bookCover
                roomAndBookInformation
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            pizzaIllustration
                .frame(maxWidth: .infinity, alignment: .trailing)
            actionButtons
        }
    }

    private var actionButtons: some View {
        let layout = showsInlineButtons
            ? AnyLayout(HStackLayout(spacing: 16))
            : AnyLayout(VStackLayout(spacing: 12))

        return layout {
            readButton
                .frame(maxWidth: showsReviewButton && showsInlineButtons ? 140 : .infinity)

            if showsReviewButton {
                reviewButton
            }
        }
        .background(alignment: .topTrailing) {
            if showsSpinningDough && !usesCompactLayout {
                // 배치 영역은 유지하고 그림만 아래쪽 기준으로 확대한다.
                // 버튼을 앞에 그려 손목 끝이 버튼 뒤로 들어가게 한다.
                DoughSpinView()
                    .frame(width: min(illustrationWidth, availableWidth), height: illustrationHeight)
                    .scaleEffect(illustrationContentScale, anchor: .bottom)
                    .offset(y: -illustrationHeight + handButtonOverlap)
                    .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder
    private var pizzaIllustration: some View {
        if isRoomFinished {
            RoomFinishedPizzaBoxView(roomId: data.id, toppings: data.members.compactMap(\.character))
                .id(data.id)
                .frame(width: min(illustrationWidth, availableWidth), height: illustrationHeight)
        } else if data.members.contains(where: { $0.id == data.myMemberId && $0.finishedAt != nil }) {
            platedPizza
        } else {
            switch readingIllustrationStage {
            case .spinningDough:
                // 화덕과 같은 공간을 확보하고, 실제 그림은 버튼 기준 overlay에 배치한다.
                Color.clear
                    .frame(width: min(illustrationWidth, availableWidth), height: illustrationHeight)
                    .accessibilityHidden(true)
            case .sauce:
                DoughSauceView()
                    .frame(width: min(illustrationWidth, availableWidth), height: illustrationHeight)
            case .toppings:
                DoughToppingsView(toppings: data.members.compactMap(\.character))
                    .frame(width: min(illustrationWidth, availableWidth), height: illustrationHeight)
            case .baked:
                // 완독 처리 전 마지막 제작 단계는 구운 피자로 표시한다.
                BakedPizzaView()
                    .frame(width: min(illustrationWidth, availableWidth), height: illustrationHeight)
            case .baking:
                PizzaOvenView()
                    .frame(width: min(illustrationWidth, availableWidth), height: illustrationHeight)
            case nil:
                Image("firepot-pizza")
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(width: illustrationWidth, height: illustrationHeight)
            }
        }
    }

    private var platedPizza: some View {
        ZStack(alignment: .topLeading) {
            // plate 에셋에는 손잡이까지 포함된다. Figma 원형 영역 밖의 손잡이도 보존한다.
            Image("plate")
                .renderingMode(.original)
                .resizable()
                .scaledToFit()
                .frame(width: 144.97, height: 146.73)
                .offset(x: -18.61)

            // 참여자 모자와 같은 완독 기준으로, 완독자의 토핑만 접시에 올린다.
            RoomPizzaView(roomId: data.id,
                          toppings: data.members.filter { $0.finishedAt != nil }.compactMap(\.character),
                          progress: 1)
                .frame(width: 104, height: 104)
                .offset(x: 12.8, y: 9.53)
        }
        .frame(width: 130, height: 123.07, alignment: .topLeading)
    }

    private var roomAndBookInformation: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(data.name)
                    .font(Font.Pretendard.headline)
                    .foregroundStyle(Color.textAccent)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(alignment: .top, spacing: 6) {
                    Image("flag")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(Color.iconSecondary)
                        .frame(width: 18, height: 18)

                    Text(readingPeriodText)
                        .font(Font.Pretendard.caption)
                        .foregroundStyle(Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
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
        BookCoverView(
            bookID: data.bookId,
            title: data.bookTitle,
            author: data.bookAuthor,
            coverImageURL: data.coverImageURL,
            coverAssetName: coverAssetName
        )
        .frame(width: usesCompactLayout ? 56 : 127,
               height: BookCoverView.height(forWidth: usesCompactLayout ? 56 : 127))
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
                    .lineLimit(1)
            }
            .foregroundStyle(showsReviewButton ? Color.textAccent : Color.textOnAccent)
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
                    .lineLimit(1)
            }
            .foregroundStyle(Color.textOnAccent)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Color.actionPrimaryBackground, in: RoundedRectangle(cornerRadius: 16))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}
