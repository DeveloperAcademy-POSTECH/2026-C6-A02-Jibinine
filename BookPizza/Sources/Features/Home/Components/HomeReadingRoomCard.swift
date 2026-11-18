//
//  HomeReadingRoomCard.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

import SwiftUI

/// 홈 상단에서 진행 중인 방의 책 정보·피자 진도와 방 선택 메뉴를 표시한다.
struct HomeReadingRoomCard: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.isDuoDevice) private var isDuoDevice
    @Environment(\.isDuoFolded) private var isDuoFolded
    let data: RoomCardDisplayData
    let rooms: [RoomCardDisplayData]
    let availableWidth: CGFloat
    let coverAssetName: String?
    let onSelectRoom: (String) -> Void
    let onReadBook: (String) -> Void
    let onOpenRoom: (String) -> Void

    /// iPad의 좁은 창에서는 정돈된 작은 카드 배치를 재사용한다. Duo의 접힘별 배치는 유지한다.
    private var usesCompactLayout: Bool {
        AppLayout.isPhone ? (!isDuoDevice || isDuoFolded) : windowLayout.isCompact
    }

    /// 표지는 세로 길이를 기준으로 두고, 가로는 공통 표지 비율로 계산한다
    private var coverHeight: CGFloat { usesCompactLayout ? 116 : 231 }
    private var contentWidth: CGFloat { max(0, availableWidth - 40) }
    // 표지·책 정보·두 피자를 한 행에 표시할 공간이 있을 때만 가로로 배치한다.
    private var showsWideContent: Bool { contentWidth >= 540 }
    private var stacksRoomPicker: Bool { !usesCompactLayout && contentWidth < 420 }
    private var coverWidth: CGFloat { BookCoverView.width(forHeight: coverHeight) }

    var body: some View {
        HomeSectionCard(
            title: String(localized: "진행 중인 교환독서"),
            accessibilityTitle: voiceOver("home.section.reading", "진행 중인 교환독서"),
            iconName: "book",
            titleLineLimit: usesCompactLayout ? 1 : nil,
            cornerRadius: 32
        ) {
            if !stacksRoomPicker { roomPicker }
        } content: {
            VStack(alignment: .leading, spacing: 16) {
                if stacksRoomPicker {
                    roomPicker
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .accessibilitySortPriority(6)
                }

                if usesCompactLayout {
                    compactWindowContent
                } else if showsWideContent {
                    wideContent
                } else {
                    compactContent
                }
            }
            .frame(maxWidth: .infinity, minHeight: usesCompactLayout ? nil : 192, alignment: .topLeading)
            .accessibilityElement(children: .contain)
        }
    }

    private var compactWindowContent: some View {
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
                .frame(maxWidth: .infinity, minHeight: coverHeight, alignment: .leading)
            }
            actionButtons
        }
    }

    private var wideContent: some View {
        HStack(alignment: .top, spacing: 20) {
            bookCover

            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 16) {
                    bookInformation
                    progressSummary
                }
                .frame(minHeight: 100, alignment: .top)

                // 표지 비율이 바뀌어도 버튼 하단이 표지 하단에 맞춰 내려오게 한다.
                Spacer(minLength: 40)
                actionButtons
            }
            .frame(maxWidth: .infinity, minHeight: coverHeight, alignment: .leading)
        }
    }

    private var compactContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            let bookLayout = contentWidth >= 300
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

    private var actionButtons: some View {
        let layout = contentWidth >= 312 && !(usesCompactLayout && dynamicTypeSize.isAccessibilitySize)
            ? AnyLayout(HStackLayout(spacing: 12))
            : AnyLayout(VStackLayout(spacing: 12))

        return layout {
            Button { onReadBook(data.id) } label: {
                actionLabel(data.readButtonTitle, iconName: "book")
            }
            .buttonStyle(HomeReadingActionButtonStyle(isPrimary: true))
            .accessibilityLabel(data.accessibilityReadAction(using: voiceOver))
            .accessibilitySortPriority(2)

            Button { onOpenRoom(data.id) } label: {
                actionLabel(String(localized: "방 들어가기"), iconName: "room")
            }
            .buttonStyle(HomeReadingActionButtonStyle(isPrimary: false))
            .accessibilityLabel(voiceOver("room.action.open", "방 들어가기"))
            .accessibilitySortPriority(1)
        }
    }

    private var roomPicker: some View {
        Menu {
            Picker(selection: Binding(
                get: { data.id },
                set: onSelectRoom
            )) {
                ForEach(rooms) { room in
                    Text(room.name).tag(room.id)
                }
            } label: {
                Text("교환독서 방")
                    .accessibilityLabel(voiceOver("home.roomPicker.name", "교환독서 방"))
            }
        } label: {
            HStack(spacing: 6) {
                Text(data.name)
                    .font(usesCompactLayout ? Font.Pretendard.caption : Font.Pretendard.headline)
                    .lineLimit(usesCompactLayout && dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .truncationMode(.tail)

                Image("chevron-down")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Color.textSecondary)
            .frame(maxWidth: usesCompactLayout ? (dynamicTypeSize.isAccessibilitySize ? .infinity : min(112, contentWidth * 0.34)) : 240, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(voiceOver("room.card.title", "교환독서 방: \(data.name)"))
        .accessibilityHint(voiceOver("home.roomPicker.hint", "진행 중인 교환독서 방을 선택할 수 있어요."))
    }

    private var bookInformation: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(data.bookTitle)
                .font(usesCompactLayout ? Font.Pretendard.title2 : Font.Pretendard.title)
                .tracking(-0.44)
                .lineLimit(dynamicTypeSize.isAccessibilitySize && usesCompactLayout ? nil : 2)

            Text(data.bookSubtitle)
                .font(usesCompactLayout ? Font.Pretendard.caption2 : Font.Pretendard.body)
                .lineLimit(usesCompactLayout && dynamicTypeSize.isAccessibilitySize ? nil : (usesCompactLayout ? 1 : 2))
        }
        .foregroundStyle(Color.textPrimary)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(data.accessibilityDetails(using: voiceOver))
        .accessibilitySortPriority(5)
    }

    private var progressSummary: some View {
        let layout = usesCompactLayout && dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
        return layout {
            RoomProgressView(
                roomId: data.id,
                toppings: data.members.compactMap(\.character),
                kind: .overall,
                progress: data.overallProgress,
                usesInlineLayout: usesCompactLayout
            )
            .accessibilitySortPriority(4)
            RoomProgressView(
                roomId: data.id,
                toppings: data.myCharacter.map { [$0] } ?? [],
                kind: .personal,
                progress: data.myProgress,
                usesInlineLayout: usesCompactLayout
            )
            .accessibilitySortPriority(3)
        }
        .fixedSize(horizontal: !(usesCompactLayout && dynamicTypeSize.isAccessibilitySize), vertical: false)
    }

    private var bookCover: some View {
        BookCoverView(
            bookID: data.bookId,
            title: data.bookTitle,
            author: data.bookAuthor,
            coverImageURL: data.coverImageURL,
            coverAssetName: coverAssetName
        )
        .frame(width: coverWidth, height: coverHeight)
        .clipped()
        .shadow(color: .shadowBookButton, radius: 10, x: 0, y: 4)
        .id(data.bookId)
        .accessibilityHidden(true)
    }

    private func actionLabel(_ title: String, iconName: String) -> some View {
        HStack(spacing: 10) {
            Image(iconName)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
            Text(title)
                .lineLimit(usesCompactLayout && dynamicTypeSize.isAccessibilitySize ? nil : 1)
        }
    }
}

private struct HomeReadingActionButtonStyle: ButtonStyle {
    let isPrimary: Bool
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let usesFlexibleHeight = (AppLayout.isPhone || windowLayout.isCompact) && dynamicTypeSize.isAccessibilitySize
        let background = isEnabled
            ? (isPrimary ? Color.actionPrimaryBackground : Color.actionRoomEntryBackground)
            : Color.actionDisabledBackground

        // SwiftUI가 연결한 이 스타일의 환경값을 사용해 활성 상태를 반영한다.
        configuration.label
            .font(Font.Pretendard.headline)
            .foregroundStyle(isPrimary ? Color.textOnAccent : Color.textAccent)
            .multilineTextAlignment(.center)
            .padding(usesFlexibleHeight ? 12 : 0)
            .frame(maxWidth: .infinity)
            .frame(height: usesFlexibleHeight ? nil : 52)
            .frame(minHeight: usesFlexibleHeight ? 52 : nil)
            .background(background, in: RoundedRectangle(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
