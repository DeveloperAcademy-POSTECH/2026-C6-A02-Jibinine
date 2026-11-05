//
//  HomeReadingRoomCard.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

import SwiftUI

/// 홈 상단에서 진행 중인 방의 책 정보·피자 진도와 방 선택 메뉴를 표시한다.
struct HomeReadingRoomCard: View {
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

    /// 펼친 Duo에서는 같은 너비의 iPad와 동일한 카드 배치를 사용한다.
    private var usesPhoneLayout: Bool { AppLayout.isPhone && (!isDuoDevice || isDuoFolded) }

    private var coverHeight: CGFloat { BookCoverView.height(forWidth: coverWidth) }
    private var contentWidth: CGFloat { max(0, availableWidth - 40) }
    // 표지·책 정보·두 피자를 한 행에 표시할 공간이 있을 때만 가로로 배치한다.
    private var showsWideContent: Bool { contentWidth >= 540 }
    private var stacksRoomPicker: Bool { !usesPhoneLayout && contentWidth < 420 }
    private var coverWidth: CGFloat { usesPhoneLayout ? 64 : 127 }

    var body: some View {
        HomeSectionCard(title: "진행 중인 교환독서", iconName: "book", titleLineLimit: usesPhoneLayout ? 1 : nil, accessory: {
            if !stacksRoomPicker { roomPicker }
        }) {
            VStack(alignment: .leading, spacing: 16) {
                if stacksRoomPicker {
                    roomPicker.frame(maxWidth: .infinity, alignment: .trailing)
                }

                if usesPhoneLayout {
                    phoneContent
                } else if showsWideContent {
                    wideContent
                } else {
                    compactContent
                }
            }
            .frame(maxWidth: .infinity, minHeight: usesPhoneLayout ? nil : 192, alignment: .topLeading)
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
        let layout = contentWidth >= 312 && !(usesPhoneLayout && dynamicTypeSize.isAccessibilitySize)
            ? AnyLayout(HStackLayout(spacing: 12))
            : AnyLayout(VStackLayout(spacing: 12))

        return layout {
            Button { onReadBook(data.id) } label: {
                actionLabel(data.readButtonTitle, iconName: "book")
            }
            .buttonStyle(HomeReadingActionButtonStyle(isPrimary: true))

            Button { onOpenRoom(data.id) } label: {
                actionLabel("방 들어가기", iconName: "room")
            }
            .buttonStyle(HomeReadingActionButtonStyle(isPrimary: false))
        }
    }

    private var roomPicker: some View {
        Menu {
            Picker("교환독서 방", selection: Binding(
                get: { data.id },
                set: onSelectRoom
            )) {
                ForEach(rooms) { room in
                    Text(room.name).tag(room.id)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(data.name)
                    .font(usesPhoneLayout ? Font.Pretendard.caption : Font.Pretendard.headline)
                    .lineLimit(usesPhoneLayout && dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .truncationMode(.tail)

                Image("chevron-down")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)
            }
            .foregroundStyle(Color.textSecondary)
            .frame(maxWidth: usesPhoneLayout ? (dynamicTypeSize.isAccessibilitySize ? .infinity : min(112, contentWidth * 0.34)) : 240, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var bookInformation: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(data.bookTitle)
                .font(usesPhoneLayout ? Font.Pretendard.title2 : Font.Pretendard.title)
                .tracking(-0.44)
                .lineLimit(dynamicTypeSize.isAccessibilitySize && usesPhoneLayout ? nil : 2)

            Text(data.bookSubtitle)
                .font(usesPhoneLayout ? Font.Pretendard.caption2 : Font.Pretendard.body)
                .lineLimit(usesPhoneLayout && dynamicTypeSize.isAccessibilitySize ? nil : (usesPhoneLayout ? 1 : 2))
        }
        .foregroundStyle(Color.textPrimary)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var progressSummary: some View {
        let layout = usesPhoneLayout && dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
        return layout {
            RoomProgressView(
                roomId: data.id,
                toppings: data.members.compactMap(\.character),
                title: "전체 진도",
                progress: data.overallProgress,
                usesInlineLayout: usesPhoneLayout
            )
            RoomProgressView(
                roomId: data.id,
                toppings: data.myCharacter.map { [$0] } ?? [],
                title: "내 진도",
                progress: data.myProgress,
                usesInlineLayout: usesPhoneLayout
            )
        }
        .fixedSize(horizontal: !(usesPhoneLayout && dynamicTypeSize.isAccessibilitySize), vertical: false)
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
    }

    private func actionLabel(_ title: String, iconName: String) -> some View {
        HStack(spacing: 10) {
            Image(iconName)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
            Text(title)
                .lineLimit(usesPhoneLayout && dynamicTypeSize.isAccessibilitySize ? nil : 1)
        }
    }
}

private struct HomeReadingActionButtonStyle: ButtonStyle {
    let isPrimary: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let usesFlexibleHeight = AppLayout.isPhone && dynamicTypeSize.isAccessibilitySize
        let background = isEnabled
            ? (isPrimary ? Color.actionPrimaryBackground : Color.actionSecondaryBackground)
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
            .background(background, in: RoundedRectangle(cornerRadius: 16))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
