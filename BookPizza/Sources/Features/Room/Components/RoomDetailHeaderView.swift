//
//  RoomDetailHeaderView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/15/26.
//

import SwiftUI

/// 방 상세 상단의 책 표지, 방·책 정보와 상태별 피자·읽기·리뷰 버튼.
struct RoomDetailHeaderView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.isDuoDevice) private var isDuoDevice
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var usesCompactLayout: Bool { windowLayout.usesCompactLayout }
    /// 접근성 글자 크기(AX1~AX5): 읽기·리뷰 버튼을 위아래로 쌓고, 버튼 글자 줄 수 제한을 푼다
    private var isLarge: Bool { dynamicTypeSize.isAccessibilitySize }
    /// 기간 깃발·책 화살표·버튼 아이콘 배율: 글자와 같이 커지되 1.5배까지
    @CappedScaledMetric private var iconScale: CGFloat = 1
    let data: RoomDetailDisplayData
    let readingIllustrationStage: RoomReadingIllustrationStage?
    /// 내 진도 (0~1). VoiceOver가 피자 단계와 함께 퍼센트로 읽는다
    let myProgress: Double?
    let availableWidth: CGFloat
    let readingPeriodText: String
    /// VoiceOver용 기간 문장 (완독 방의 "2026/10/25~10/25" 같은 기호를 말로 풀어 읽기)
    let readingPeriodAccessibilityText: String
    let readButtonTitle: String
    let isMyReadingFinished: Bool
    let isRoomFinished: Bool
    let showsReviewButton: Bool
    let coverAssetName: String?
    let onReadBook: () -> Void
    let onOpenBook: () -> Void
    let onWriteReview: () -> Void

    // 표지·책 정보·화덕을 같은 줄에 둘 수 있는 공간이 있을 때만 기존 가로 배치를 사용한다.
    private var showsWideContent: Bool { availableWidth >= 600 }
    private var buttonsWidth: CGFloat { availableWidth - (showsWideContent ? 147 : 0) }
    private var showsInlineButtons: Bool { buttonsWidth >= 340 && !isLarge }
    private var showsSpinningDough: Bool {
        !isRoomFinished && readingIllustrationStage == .spinningDough
    }
    private let illustrationWidth: CGFloat = 183.26
    private let illustrationHeight: CGFloat = 130
    private let illustrationContentScale: CGFloat = 1.2
    private let handButtonOverlap: CGFloat = 4

    /// 아이폰 헤더 그림의 세로 위치
    /// - 반죽 돌리기: 손목이 읽기 버튼에 닿도록 버튼 쪽으로 내린다
    /// - 그 외 단계: 아이패드처럼 읽기 버튼과 간격을 둔다
    private var phoneIllustrationOffset: CGFloat {
        if isDuoDevice { return -12 }
        return showsSpinningDough ? 20 : 0
    }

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
                        .foregroundStyle(Color.brandBrown)
                        .lineLimit(2)
                        .accessibilityLabel(voiceOver("room.card.name", "방 이름: \(data.name)"))
                        .accessibilityAddTraits(.isHeader)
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
                    .accessibilityLabel(bookAccessibilityLabel)
                    .accessibilityHint(voiceOver("room.detail.book.hint", "책 상세 정보 보기"))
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
                .offset(y: phoneIllustrationOffset)
                .allowsHitTesting(isRoomFinished)
                // 전원 완독 피자박스는 자체 버튼 안내를 쓰고, 그 외에는 내 피자 단계를 한 문장으로 읽는다
                .myPizzaAccessibility(myPizzaAccessibilityContent, hint: pizzaAccessibilityHint)
            }
            actionButtons
        }
    }

    /// 넓은 화면에서 버튼 위 영역의 최소 높이: 표지 높이 - 간격(28) - 버튼 높이(52)
    /// - 글자가 커져 정보가 길어지면 그만큼 늘어난다
    private var wideTopMinHeight: CGFloat {
        max(illustrationHeight, bookCoverHeight - 28 - 52)
    }

    private var wideContent: some View {
        HStack(alignment: .top, spacing: 20) {
            bookCover

            VStack(alignment: .leading, spacing: 28) {
                HStack(alignment: .top, spacing: 0) {
                    roomAndBookInformation
                        .frame(maxWidth: .infinity, alignment: .leading)

                    // 그림은 버튼 바로 위에 붙도록 아래쪽에 맞춘다 (버튼을 내린 만큼 같이 내려감)
                    pizzaIllustration
                        .myPizzaAccessibility(myPizzaAccessibilityContent, hint: pizzaAccessibilityHint)
                        .frame(minHeight: wideTopMinHeight, alignment: .bottom)
                }
                // 버튼 밑선이 책 표지 밑선과 맞도록 위쪽 영역 높이를 확보한다
                .frame(minHeight: wideTopMinHeight, alignment: .top)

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
                .myPizzaAccessibility(myPizzaAccessibilityContent, hint: pizzaAccessibilityHint)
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
                    // 버튼 뒤에 그린 장식. 내 피자 단계는 pizzaIllustration 자리에서 읽는다
                    .accessibilityHidden(true)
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
                // VoiceOver에서는 이 자리에서 내 피자 단계를 읽는다 (myPizzaAccessibility)
                Color.clear
                    .frame(width: min(illustrationWidth, availableWidth), height: illustrationHeight)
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
                    .foregroundStyle(Color.brandBrown)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(voiceOver("room.card.name", "방 이름: \(data.name)"))
                    .accessibilityAddTraits(.isHeader)

                HStack(alignment: .top, spacing: 6) {
                    Image("flag")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(Color.iconSecondary)
                        .frame(width: 18 * iconScale, height: 18 * iconScale)
                        .accessibilityHidden(true)

                    Text(readingPeriodText)
                        .font(Font.Pretendard.caption)
                        .foregroundStyle(Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(voiceOver("room.detail.period", "교환독서 기간: \(readingPeriodAccessibilityText)"))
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
                            .frame(width: 24 * iconScale, height: 24 * iconScale)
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
            .accessibilityLabel(bookAccessibilityLabel)
            .accessibilityHint(voiceOver("room.detail.book.hint", "책 상세 정보 보기"))
        }
    }

    /// 표지는 세로 길이를 기준으로 두고, 가로는 공통 표지 비율로 계산한다
    private var bookCoverHeight: CGFloat { usesCompactLayout ? 102 : 231 }

    private var bookCover: some View {
        BookCoverView(
            bookID: data.bookId,
            title: data.bookTitle,
            author: data.bookAuthor,
            coverImageURL: data.coverImageURL,
            coverAssetName: coverAssetName
        )
        .frame(width: BookCoverView.width(forHeight: bookCoverHeight), height: bookCoverHeight)
        .clipped()
        // 제목·저자는 옆의 책 정보 버튼에서 읽으므로 표지는 건너뛴다 (방 카드와 같은 방식)
        .accessibilityHidden(true)
    }

    private var readButton: some View {
        Button(action: onReadBook) {
            HStack(spacing: 10) {
                Image("book")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24 * iconScale, height: 24 * iconScale)
                    .foregroundStyle(showsReviewButton ? Color.textAccent : Color.iconOnAccent)
                    .accessibilityHidden(true)

                Text(readButtonTitle)
                    .font(Font.Pretendard.headline)
                    // 접근성 글자 크기에서는 버튼을 위아래로 쌓아 폭이 넓으니, 그래도 넘치면 줄바꿈
                    .lineLimit(isLarge ? nil : 1)
                    .multilineTextAlignment(.center)
            }
            // 기본 크기에서는 높이 52 그대로, 글자가 커지면 늘어난다 (공통 버튼과 같은 여백)
            .padding(.horizontal, ButtonLayout.horizontalPadding)
            .padding(.vertical, ButtonLayout.verticalPadding)
            // 리뷰 버튼이 함께 보일 때는 리뷰 버튼을 강조하고, 그 외에는 이어읽기를 주 버튼 색으로 보여 준다
            .foregroundStyle(showsReviewButton ? Color.textAccent : Color.textOnAccent)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                showsReviewButton ? Color.surfaceEmphasized : Color.actionPrimaryBackground,
                in: RoundedRectangle(cornerRadius: 16)
            )
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isMyReadingFinished
            ? voiceOver("room.action.read", "책 읽기")
            : voiceOver("room.detail.resume", "책 이어 읽기"))
        .accessibilityHint(voiceOver("room.detail.read.hint", "\(data.bookTitle) 책을 펼쳐요"))
    }

    private var reviewButton: some View {
        Button(action: onWriteReview) {
            HStack(spacing: 10) {
                Image("pen")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24 * iconScale, height: 24 * iconScale)
                    .accessibilityHidden(true)

                Text("완독 리뷰 남기기")
                    .font(Font.Pretendard.headline)
                    // 접근성 글자 크기에서는 버튼을 위아래로 쌓아 폭이 넓으니, 그래도 넘치면 줄바꿈
                    .lineLimit(isLarge ? nil : 1)
                    .multilineTextAlignment(.center)
            }
            // 기본 크기에서는 높이 52 그대로, 글자가 커지면 늘어난다 (공통 버튼과 같은 여백)
            .padding(.horizontal, ButtonLayout.horizontalPadding)
            .padding(.vertical, ButtonLayout.verticalPadding)
            .foregroundStyle(Color.textOnAccent)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Color.actionPrimaryBackground, in: RoundedRectangle(cornerRadius: 16))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(voiceOver("room.detail.review", "완독 리뷰 남기기"))
        .accessibilityHint(voiceOver("room.detail.review.hint", "이 책의 별점과 리뷰를 남겨요"))
    }

    // MARK: - VoiceOver

    /// 책 정보 버튼에서 제목 다음에 읽을 문장. 예) "한강 지음. 문학동네, 2014년 출판"
    private var bookAccessibilityLabel: String {
        if voiceOver.locale.language.languageCode?.identifier == "ko", let subtitle = data.bookAccessibilitySubtitle {
            return "책 제목: \(data.bookTitle). \(subtitle)"
        }
        return voiceOver("room.card.bookInformation", "책 제목: \(data.bookTitle). 작가 및 출판 정보: \(data.bookSubtitle)")
    }

    private var pizzaAccessibilityHint: String {
        voiceOver("room.detail.pizza.hint", "진도가 오를수록 피자가 도우, 소스, 토핑, 화덕 순서로 만들어지고, 다 읽으면 완성돼요")
    }

    /// 내 피자(내 진도에 따라 바뀌는 그림)를 VoiceOver로 읽을 내용. 전원 완독 피자박스는 자체 안내를 쓰므로 nil
    /// - 처음 듣는 사람도 바로 이해하도록 진도 퍼센트를 먼저(라벨), 피자 단계는 그다음(값)에 읽는다
    ///   예) "내 진도 70%, 피자 화덕에 굽기 단계"
    private var myPizzaAccessibilityContent: (label: String, value: String)? {
        if isRoomFinished { return nil }
        if data.members.contains(where: { $0.id == data.myMemberId && $0.finishedAt != nil }) {
            return (voiceOver("room.detail.progress.complete", "내 진도 100%"), voiceOver("room.detail.pizza.complete", "완독, 접시에 담긴 피자"))
        }
        guard let readingIllustrationStage, let myProgress else { return (voiceOver("room.detail.progress.unknown", "내 진도 정보 없음"), "") }
        let percent = myProgress.formatted(.percent.precision(.fractionLength(0)))
        return (voiceOver("room.detail.progress.percent", "내 진도 \(percent)"), readingIllustrationStage.accessibilityDescription(using: voiceOver))
    }
}

private extension View {
    /// 내 피자 그림을 한 요소로 묶어 진도와 단계만 읽는다 (애니메이션 속 손·연기 같은 부분은 읽지 않음)
    /// - nil이면(전원 완독 피자박스) 그대로 둔다
    @ViewBuilder
    func myPizzaAccessibility(_ content: (label: String, value: String)?, hint: String) -> some View {
        if let content {
            accessibilityElement(children: .ignore)
                .accessibilityLabel(content.label)
                .accessibilityValue(content.value)
                .accessibilityHint(hint)
        } else {
            self
        }
    }
}
