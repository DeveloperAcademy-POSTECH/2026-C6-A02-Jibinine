//
//  RoomCardView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/12/26.
//

import SwiftUI

/// 표시 데이터만 렌더링하고, 화면 이동은 호출하는 쪽에 맡기는 방 카드.
struct RoomCardView: View {
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.voiceOverLocalization) private var voiceOver
    private var usesCompactLayout: Bool { windowLayout.usesCompactLayout }
    let data: RoomCardDisplayData
    let availableWidth: CGFloat
    let onOpenRoom: (String) -> Void
    let onReadBook: (String) -> Void
    var usesSidebarLayout = false
    var isSelected = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let cardPadding: CGFloat = 20
    // 기본·사이드바 배치 모두 내부 버튼 반경에 카드 여백을 더해 맞춘다.
    private var cardCornerRadius: CGFloat { 12 + cardPadding }
    private var contentWidth: CGFloat { max(0, availableWidth - cardPadding * 2) }
    /// 표지는 세로 길이를 기준으로 두고, 가로는 공통 표지 비율로 계산한다
    private var bookCoverHeight: CGFloat { usesSidebarLayout ? 73 : (usesCompactLayout ? 116 : 182) }
    private var bookCoverWidth: CGFloat { BookCoverView.width(forHeight: bookCoverHeight) }
    private var showsHorizontalContent: Bool {
        !dynamicTypeSize.isAccessibilitySize && contentWidth >= 447
    }

    var body: some View {
        VStack(alignment: .leading, spacing: usesSidebarLayout ? 12 : 20) {
            header

            if usesSidebarLayout {
                sidebarContent
            } else if usesCompactLayout {
                phoneContent
            } else if showsHorizontalContent {
                horizontalContent
            } else {
                verticalContent
            }
        }
        .padding(cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: cardCornerRadius)
                .fill(isSelected ? Color.selectionBookBackgroundSelected : RoomCardStyle.background)
                .shadow(color: isSelected ? .clear : .shadowCard, radius: 10)
                // 카드 전체에 먼저 초점을 두어 하나의 방임을 알린 뒤 내부 요소를 탐색한다.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(voiceOver("room.card.title", "교환독서 방: \(data.name)"))
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(voiceOver("room.detail.hint", "방 상세 보기"))
                .accessibilityAction { onOpenRoom(data.id) }
                .accessibilitySortPriority(9)
        }
        .contentShape(RoundedRectangle(cornerRadius: cardCornerRadius))
        .onTapGesture { onOpenRoom(data.id) }
        // 카드 전체 → 내부 정보·버튼 → 다음 카드 전체 순서를 유지한다.
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text(verbatim: voiceOver("room.action.open", "방 들어가기"))) {
            onOpenRoom(data.id)
        }
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    @ViewBuilder
    private var header: some View {
        if usesSidebarLayout {
            HStack(alignment: .center, spacing: 8) {
                roomTitle.frame(maxWidth: .infinity, alignment: .leading)
                statusIndicators
            }
        } else if (usesCompactLayout && dynamicTypeSize.isAccessibilitySize) || (!usesCompactLayout && (contentWidth < 400 || dynamicTypeSize.isAccessibilitySize)) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 12) {
                    roomTitle.frame(maxWidth: .infinity, alignment: .leading)
                    statusIndicators
                }
                memberAvatars
            }
        } else {
            HStack(alignment: .top, spacing: 12) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        roomTitle.fixedSize(horizontal: true, vertical: false)
                        memberAvatars
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        roomTitle
                        memberAvatars
                    }
                }
                Spacer(minLength: 0)
                statusIndicators
            }
        }
    }

    private var roomTitle: some View {
        HStack(spacing: 8) {
            roomName
            if let icon = data.mode.iconAssetName {
                Image(icon)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: usesCompactLayout ? 16 : 20, height: usesCompactLayout ? 16 : 20)
                    .foregroundStyle(Color.iconAccent)
                    .accessibilityLabel(modeAccessibilityLabel)
                    .accessibilityRemoveTraits(.isImage)
                    .accessibilitySortPriority(7.5)
            }
        }
    }

    private var modeAccessibilityLabel: String {
        switch data.mode {
        case .basic: voiceOver("room.card.mode.basic", "모드: 기본")
        case .voice: voiceOver("room.card.mode.voice", "모드: 음성모드")
        case .image: voiceOver("room.card.mode.image", "모드: 이미지모드")
        }
    }

    private var statusIndicators: some View {
        HStack(spacing: 6) {
            // 알람은 이 방의 읽지 않은 알림 유무다. 내용은 방 상세에서 확인한다.
            Image(data.hasUnreadNotifications ? "bell" : "alarm-blank")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(data.hasUnreadNotifications ? Color.iconAccent : Color.iconSecondary)
                .frame(width: usesSidebarLayout ? 16 : 24, height: usesSidebarLayout ? 16 : 24)
                .accessibilityLabel(data.accessibilityNotifications(using: voiceOver))
                .accessibilityRemoveTraits(.isImage)
                .accessibilitySortPriority(6)
            statusBadge
        }
    }

    private var roomName: some View {
        Text(data.name)
            .font(Font.Pretendard.headline)
            .foregroundStyle(RoomCardStyle.accent)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : (usesCompactLayout ? 1 : 2))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(voiceOver("room.card.name", "방 이름: \(data.name)"))
            // 우선순위는 카드 컨테이너 안에서만 적용해 가로·세로 배치의 읽는 순서를 맞춘다.
            .accessibilitySortPriority(8)
    }

    private var memberAvatars: some View {
        HStack(spacing: -5.7) {
            ForEach(data.members) { member in
                Group {
                    if let character = member.character {
                        Image(character.assetName)
                            .renderingMode(.original)
                            .resizable()
                            .scaledToFit()
                    } else {
                        Text(String(member.nickname.prefix(1)))
                            .font(Font.Pretendard.caption3)
                            .foregroundStyle(Color.textSecondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color.selectionChipBackgroundDefault, in: Circle())
                    }
                }
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(data.accessibilityParticipants(using: voiceOver))
        .accessibilityValue(data.accessibilityParticipantCount(using: voiceOver))
        .accessibilitySortPriority(7)
    }

    private var statusBadge: some View {
        Text(statusTitle)
            .font(usesSidebarLayout ? Font.Pretendard.caption3 : Font.Pretendard.label)
            .foregroundStyle(RoomCardStyle.onAccent)
            .padding(.horizontal, usesSidebarLayout ? 8 : 12)
            .padding(.vertical, usesSidebarLayout ? 6 : 8)
            .background(statusColor, in: Capsule())
            .fixedSize()
            .accessibilityLabel(data.accessibilityStatus(using: voiceOver))
            .accessibilitySortPriority(5.5)
    }

    private var statusTitle: String {
        data.status == .finished ? "완독" : "진행 중"
    }

    private var statusColor: Color {
        data.status == .finished ? Color.iconSecondary : Color.iconAccentMuted
    }

    /// 선택과 식별에 필요한 정보만 남기고, 진도와 읽기 버튼은 오른쪽 상세에서 보여준다.
    private var sidebarContent: some View {
        HStack(alignment: .top, spacing: 12) {
            bookCover
            VStack(alignment: .leading, spacing: 8) {
                bookInformation
                HStack(spacing: 4) {
                    Image("people")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 14, height: 14)
                        .accessibilityHidden(true)
                    Text("\(data.members.count)명")
                        .font(Font.Pretendard.caption3)
                }
                .foregroundStyle(Color.textSecondary)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(voiceOver("room.card.sidebar.participantCount", "참여자 \(data.members.count)명"))
                .accessibilitySortPriority(4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var phoneContent: some View {
        VStack(spacing: 16) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
            layout {
                bookCover
                VStack(alignment: .leading, spacing: 0) {
                    bookInformation
                    Spacer(minLength: 12)
                    progressSummary
                }
                .frame(maxWidth: .infinity, minHeight: bookCoverHeight, alignment: .leading)
            }
            actionButtons
        }
    }

    private var horizontalContent: some View {
        HStack(alignment: .top, spacing: 20) {
            bookCover
            VStack(alignment: .leading, spacing: 32) {
                HStack(alignment: .top, spacing: 16) {
                    bookInformation
                    progressSummary
                }
                .frame(minHeight: 108, alignment: .top)
                actionButtons
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var verticalContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            let bookLayout = contentWidth >= 300 && !dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(HStackLayout(alignment: .top, spacing: 20))
                : AnyLayout(VStackLayout(alignment: .leading, spacing: 16))

            bookLayout {
                bookCover
                bookInformation
            }
            progressSummary
                .frame(maxWidth: .infinity, alignment: .trailing)
            actionButtons
        }
    }

    private var bookCover: some View {
        BookCoverView(
            bookID: data.bookId,
            title: data.bookTitle,
            author: data.bookAuthor,
            coverImageURL: data.coverImageURL
        )
        .frame(width: bookCoverWidth, height: bookCoverHeight)
        .clipped()
        .accessibilityHidden(true)
    }

    private var bookInformation: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(data.bookTitle)
                .font(usesSidebarLayout ? Font.Pretendard.headline : (usesCompactLayout ? Font.Pretendard.title2 : Font.Pretendard.title))
                .tracking(-0.44)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
            Text(usesSidebarLayout ? data.bookAuthor : data.bookSubtitle)
                .font(usesCompactLayout ? Font.Pretendard.caption2 : Font.Pretendard.body)
                .lineLimit(usesCompactLayout && !dynamicTypeSize.isAccessibilitySize ? 1 : nil)
        }
        .foregroundStyle(RoomCardStyle.primaryText)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(data.accessibilityBookInformation(using: voiceOver))
        .accessibilitySortPriority(5)
    }

    @ViewBuilder
    private var progressSummary: some View {
        if data.status == .finished {
            RoomPizzaView(roomId: data.id, toppings: teamToppings, progress: 1)
                .frame(width: usesCompactLayout ? 32 : 60, height: usesCompactLayout ? 32 : 60)
                .accessibilityHidden(true)
        } else {
            let layout = usesCompactLayout && dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
            layout {
                RoomProgressView(roomId: data.id, toppings: teamToppings, kind: .overall, progress: data.overallProgress, usesInlineLayout: usesCompactLayout)
                    .accessibilitySortPriority(4)
                RoomProgressView(roomId: data.id, toppings: data.myCharacter.map { [$0] } ?? [], kind: .personal, progress: data.myProgress, usesInlineLayout: usesCompactLayout)
                    .accessibilitySortPriority(3)
            }
            .fixedSize(horizontal: !(usesCompactLayout && dynamicTypeSize.isAccessibilitySize), vertical: false)
        }
    }

    private var teamToppings: [RoomCardCharacter] {
        data.members.compactMap(\.character)
    }

    private var actionButtons: some View {
        // 가로 배치에서는 표지와 간격 20pt를 제외한 너비가 버튼에 배정된다.
        let buttonsWidth = contentWidth - (showsHorizontalContent ? bookCoverWidth + 20 : 0)
        let layout = (AppLayout.isPhone || buttonsWidth >= 312) && !dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(HStackLayout(spacing: 12))
            : AnyLayout(VStackLayout(spacing: 12))

        return layout { actions }
    }

    @ViewBuilder
    private var actions: some View {
        Button { onReadBook(data.id) } label: {
            actionLabel(data.readButtonTitle, icon: "book")
        }
        .buttonStyle(RoomCardButtonStyle(background: .actionPrimaryBackground))
        .accessibilityLabel(voiceOver("room.card.readBook", "\(data.bookTitle), \(data.accessibilityReadAction(using: voiceOver))"))
        .accessibilitySortPriority(2)
        Button { onOpenRoom(data.id) } label: {
            actionLabel("방 들어가기", icon: "room")
        }
        .buttonStyle(RoomCardButtonStyle(background: .actionSecondaryBackground, foreground: .textAccent))
        .accessibilityLabel(voiceOver("room.card.openRoom", "\(data.name), 방 들어가기"))
        .accessibilitySortPriority(1)
    }

    private func actionLabel(_ title: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(icon)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
            Text(title)
                .lineLimit(1)
        }
    }
}

private struct RoomCardButtonStyle: ButtonStyle {
    let background: Color
    var foreground: Color = .textOnAccent

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Font.Pretendard.headline)
            .foregroundStyle(foreground)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(background, in: RoundedRectangle(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// 공통 시맨틱 컬러를 사용하는 카드 내부 스타일.
private enum RoomCardStyle {
    static let background = Color.surfaceEmphasized
    static let accent = Color.textAccent
    static let primaryText = Color.textPrimary
    static let onAccent = Color.textOnAccent
}

#Preview("방 카드", traits: .sizeThatFitsLayout) {
    let _ = RoomPreviewFonts.registerIfNeeded()

    RoomCardView(
        data: RoomCardPreviewData.reading,
        availableWidth: 565,
        onOpenRoom: { _ in },
        onReadBook: { _ in }
    )
    .frame(width: 565)
    .padding(32)
    .background(Color.surfaceCanvas)
}

#Preview("음성·이미지 모드 카드", traits: .sizeThatFitsLayout) {
    let _ = RoomPreviewFonts.registerIfNeeded()

    VStack(spacing: 20) {
        RoomCardView(data: RoomCardPreviewData.voice, availableWidth: 350, onOpenRoom: { _ in }, onReadBook: { _ in })
        RoomCardView(data: RoomCardPreviewData.image, availableWidth: 350, onOpenRoom: { _ in }, onReadBook: { _ in })
    }
    .frame(width: 350)
    .padding(20)
    .background(Color.surfaceCanvas)
}

#Preview("듀오 사이드바 · 모드 카드", traits: .sizeThatFitsLayout) {
    let _ = RoomPreviewFonts.registerIfNeeded()

    VStack(spacing: 16) {
        RoomCardView(data: RoomCardPreviewData.voice, availableWidth: 320, onOpenRoom: { _ in }, onReadBook: { _ in }, usesSidebarLayout: true)
        RoomCardView(data: RoomCardPreviewData.image, availableWidth: 320, onOpenRoom: { _ in }, onReadBook: { _ in }, usesSidebarLayout: true)
    }
    .frame(width: 320)
    .padding(20)
    .background(Color.surfaceCanvas)
}
